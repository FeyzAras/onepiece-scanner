import 'dart:convert';

import 'angaben.dart';
import 'card_matcher.dart';
import 'card_model.dart';
import 'card_versions.dart';
import 'csv_reader.dart';
import 'druck_karte.dart';
import 'spiel.dart';
import 'spiel_import.dart';
import 'widgets.dart' show tausender;

/// Woher eine eingelesene Liste stammt.
enum ImportFormat {
  /// Die eigene Sicherungsdatei (JSON). Einzige verlustfreie Quelle.
  sicherung,

  /// Die eigene CSV. Enthaelt Ordner und Preiswahl, aber nicht jeden Einzelscan.
  eigeneCsv,

  /// Bestandsexport aus einem Cardmarket-Konto.
  cardmarketCsv,

  /// Irgendeine andere Tabelle, in der eine Spalte Kartennummern enthaelt.
  allgemeineCsv,

  /// Freier Text: Deckliste (`4xOP01-001`) oder eine Nummer je Zeile.
  textListe,

  /// Nichts Verwertbares gefunden.
  unbekannt,
}

extension ImportFormatLabel on ImportFormat {
  String get label => switch (this) {
        ImportFormat.sicherung => 'Sicherungsdatei',
        ImportFormat.eigeneCsv => 'Eigener CSV-Export',
        ImportFormat.cardmarketCsv => 'Cardmarket-Export',
        ImportFormat.allgemeineCsv => 'Tabelle mit Kartennummern',
        ImportFormat.textListe => 'Kartenliste',
        ImportFormat.unbekannt => 'nicht erkannt',
      };
}

/// Wie die eingelesenen Karten mit dem Bestand verrechnet werden.
enum ImportMode {
  /// Alles obendrauf. Der Normalfall beim Einlesen einer Liste.
  dazu,

  /// Nur so viel ergaenzen, dass die angegebene Anzahl erreicht wird.
  /// Fuer Listen, die man schon halb abgescannt hat.
  auffuellen,

  /// Zielbereich leeren und neu befuellen. Fuer die Wiederherstellung.
  ersetzen,
}

extension ImportModeLabel on ImportMode {
  String get label => switch (this) {
        ImportMode.dazu => 'dazuzählen',
        ImportMode.auffuellen => 'auf Anzahl auffüllen',
        ImportMode.ersetzen => 'ersetzen',
      };
}

/// Eine eingelesene Zeile - zugeordnet oder nicht.
class ImportRow {
  final int zeile;
  final String roh;
  final OpCard? card;
  final int anzahl;

  /// Ordnername aus der Datei, falls vorhanden.
  final String? ordnerName;

  /// Ordner-ID aus der Datei, falls vorhanden.
  final String? ordnerId;

  /// Gewaehlte Preisversion aus der Datei, falls vorhanden.
  final int? preiswahl;

  /// Sprache, Zustand und Tausch-Merker aus der Datei.
  final Angaben angaben;

  /// Erklaerung, wenn die Zuordnung nicht geradlinig war.
  final String? hinweis;

  const ImportRow({
    required this.zeile,
    required this.roh,
    this.card,
    this.anzahl = 1,
    this.ordnerName,
    this.ordnerId,
    this.preiswahl,
    this.angaben = Angaben.leer,
    this.hinweis,
  });

  bool get zugeordnet => card != null;
}

/// Die Spalten fuer Sprache, Zustand und Tausch-Merker einer Tabelle.
class AngabenSpalten {
  final int? _sprache, _zustand, _tausch;
  int _unbekannt = 0;

  AngabenSpalten(Map<String, int> index)
      : _sprache = CsvReader.findColumn(index, ['language', 'sprache', 'idlanguage', 'card language']),
        _zustand = CsvReader.findColumn(index, ['condition', 'zustand', 'card condition']),
        _tausch = CsvReader.findColumn(index, ['zum tauschen']);

  Angaben lies(List<String> zeile) {
    final sprache = CsvReader.field(zeile, _sprache), zustand = CsvReader.field(zeile, _zustand);
    final a = Angaben(
      sprache: Sprache.ausText(sprache) ?? Sprache.ausCardmarketNummer(sprache),
      zustand: Zustand.ausText(zustand),
      tausch: CsvReader.field(zeile, _tausch).toLowerCase() == 'ja',
    );
    if ((sprache.isNotEmpty && a.sprache == null) || (zustand.isNotEmpty && a.zustand == null)) _unbekannt++;
    return a;
  }

  /// Nach dem Lesen aller Zeilen: Was die App nicht verstand, darf nicht unbemerkt wegfallen.
  List<String> get warnungen => [
        if (_unbekannt > 0)
          'Bei $_unbekannt Zeile(n) steht eine Sprache oder ein Zustand, den die App nicht kennt. '
              'Diese Karten kommen ohne die Angabe in die Sammlung.',
      ];
}

/// Ergebnis des Einlesens - Grundlage fuer die Vorschau.
class ImportResult {
  final ImportFormat format;

  /// false, wenn das Format nur vermutet wurde. Dann sollte der Nutzer es
  /// ueberstimmen koennen.
  final bool sicher;

  final List<ImportRow> zeilen;

  /// Meldungen, die der Nutzer vor dem Uebernehmen sehen muss.
  final List<String> warnungen;

  /// Nur bei [ImportFormat.sicherung]: der gespeicherte Zustand als JSON-Text,
  /// zum direkten Einspielen ueber `CollectionStore.importRaw`.
  final String? sicherungRoh;

  const ImportResult({
    required this.format,
    required this.sicher,
    required this.zeilen,
    this.warnungen = const [],
    this.sicherungRoh,
  });

  List<ImportRow> get treffer => zeilen.where((z) => z.zugeordnet).toList();
  List<ImportRow> get fehler => zeilen.where((z) => !z.zugeordnet).toList();
  List<ImportRow> get korrigiert =>
      zeilen.where((z) => z.zugeordnet && z.hinweis != null).toList();

  /// Anzahl tatsaechlicher Karten (Dubletten mitgezaehlt).
  int get kartenAnzahl => treffer.fold(0, (s, z) => s + z.anzahl);

  /// Verschiedene Karten.
  int get verschiedene => treffer.map((z) => z.card!.id).toSet().length;

  bool get leer => treffer.isEmpty;
}

/// Liest Kartenlisten aus verschiedenen Quellen ein.
///
/// Bewusst vollstaendig frei von Oberflaeche und Dateisystem: So laesst sich jedes
/// Format ohne Geraet testen, und genau das ist noetig - ein Import, der still das
/// Falsche tut, ist schlimmer als gar keiner.
class CollectionImport {
  /// Hoechstmenge je Zeile. Die Sammlung selbst hat keine Obergrenze (bis v0.23 brach ein Import
  /// bei 5.000 Karten ab) - das hier faengt nur Tippfehler wie `99999999x` ab: Jede Einzelkarte
  /// ist ein eigenes Objekt, und so viele hielten die App an.
  static const maxProZeile = 10000;

  /// Ab dieser Stueckzahl nennt die Vorschau eine Zeile zum Nachpruefen.
  static const auffaelligAb = 100;

  static int begrenzt(int anzahl) => anzahl > maxProZeile ? maxProZeile : anzahl;

  /// Spaltennamen, an denen ein Cardmarket-Export zu erkennen ist.
  static const _cardmarketSpalten = [
    'idarticle',
    'idproduct',
    'english name',
    'local name',
    'exp.',
    'exp. name',
    'isfoil',
    'isplayset',
    'issigned',
    'collector number',
    // Die Cardmarket-Datei dieser App bzw. das TCGPowerTools-Format
    'cardmarketid',
    'cn',
  ];

  // ---------------------------------------------------------------- Erkennung

  /// Raet das Format. Zweiter Rueckgabewert sagt, wie sicher das ist.
  static (ImportFormat, bool) detect(String text) {
    final roh = CsvReader.stripBom(text).trim();
    if (roh.isEmpty) return (ImportFormat.unbekannt, true);

    // 1. Eigene Sicherung - eindeutig an der Kennung
    if (roh.startsWith('{')) {
      try {
        final map = jsonDecode(roh);
        if (map is Map && map['kind'] == 'collection-backup') {
          return (ImportFormat.sicherung, true);
        }
        if (map is Map && map['scans'] is List) {
          // Der nackte gespeicherte Zustand, ohne Umschlag
          return (ImportFormat.sicherung, false);
        }
      } catch (_) {
        // kein JSON - weiter unten als Text behandeln
      }
    }

    // 2. Sieht das nach einer Tabelle aus?
    final zeilen = CsvReader.parse(roh);
    if (zeilen.length >= 2 && _spaltenStabil(zeilen)) {
      final index = CsvReader.headerIndex(zeilen.first);

      if (index.containsKey('kartennummer')) return (ImportFormat.eigeneCsv, true);

      final treffer = _cardmarketSpalten.where(index.containsKey).length;
      if (treffer >= 2) return (ImportFormat.cardmarketCsv, true);

      if (_nummernSpalte(zeilen) != null) return (ImportFormat.allgemeineCsv, false);
    }

    // 3. Freier Text
    return _nummerImText.hasMatch(roh)
        ? (ImportFormat.textListe, true)
        : (ImportFormat.unbekannt, true);
  }

  /// Eine Tabelle hat ueber die ersten Zeilen hinweg etwa gleich viele Spalten.
  /// Fliesstext hat das nicht.
  static bool _spaltenStabil(List<List<String>> zeilen) {
    final probe = zeilen.take(10).toList();
    if (probe.first.length < 3) return false;
    final soll = probe.first.length;
    return probe.every((z) => (z.length - soll).abs() <= 1);
  }

  /// Sucht die Spalte, in der ueberwiegend Kartennummern stehen.
  static int? _nummernSpalte(List<List<String>> zeilen) {
    final daten = zeilen.skip(1).take(20).toList();
    if (daten.isEmpty) return null;
    var beste = -1;
    var besteQuote = 0.0;
    for (var spalte = 0; spalte < zeilen.first.length; spalte++) {
      var treffer = 0;
      for (final z in daten) {
        if (spalte < z.length && _nummerImText.hasMatch(z[spalte])) treffer++;
      }
      final quote = treffer / daten.length;
      if (quote > besteQuote) {
        besteQuote = quote;
        beste = spalte;
      }
    }
    return besteQuote > 0.6 ? beste : null;
  }

  // ------------------------------------------------------------------ Einlesen

  /// Liest eine Liste ein. [alsFormat] ueberstimmt die Erkennung.
  ///
  /// [versionen] hilft bei Cardmarket-Dateien: Darueber findet eine Produktnummer auch
  /// Versionen, die der Katalog nicht als automatische kennt (Asien-Auflage, Nachdruck),
  /// und die Version wird als Wahl uebernommen.
  ///
  /// [katalog] steht fuer eines der anderen Spiele: Dort bestimmt der Name die Karte, nicht
  /// die Nummer - siehe [SpielImport].
  static ImportResult read(
    String text, {
    required CardMatcher matcher,
    ImportFormat? alsFormat,
    VersionsDaten? versionen,
    SpielKatalog? katalog,
  }) {
    if (katalog != null) {
      return SpielImport.read(text, katalog: katalog, matcher: matcher, alsFormat: alsFormat, versionen: versionen);
    }
    final erkannt = detect(text);
    final format = alsFormat ?? erkannt.$1;
    final sicher = alsFormat != null ? true : erkannt.$2;

    final ergebnis = switch (format) {
      ImportFormat.sicherung => lesSicherung(text, matcher),
      ImportFormat.eigeneCsv => lesEigeneCsv(text, matcher),
      ImportFormat.cardmarketCsv => _lesCardmarketCsv(text, matcher, versionen),
      ImportFormat.allgemeineCsv => _lesAllgemeineCsv(text, matcher),
      ImportFormat.textListe => _lesText(text, matcher),
      ImportFormat.unbekannt => const ImportResult(
          format: ImportFormat.unbekannt,
          sicher: true,
          zeilen: [],
          warnungen: ['In dieser Datei steht keine einzige Kartennummer.'],
        ),
    };

    return ImportResult(
      format: format,
      sicher: sicher,
      zeilen: ergebnis.zeilen,
      warnungen: [
        ...ergebnis.warnungen,
        // Was die App selbst gesichert hat, braucht keine Nachfrage
        if (format != ImportFormat.sicherung) ...mengenWarnungen(ergebnis.zeilen),
      ],
      sicherungRoh: ergebnis.sicherungRoh,
    );
  }

  /// "Auf Anzahl auffuellen": wie viele Exemplare je Zeile noch dazukommen. [stelle] ist die
  /// Karte in ihrem Ordner.
  ///
  /// Dieselbe Karte steht je Sprache und Zustand in einer eigenen Zeile. Zuerst zaehlt, was
  /// genau passt; andere Exemplare derselben Karte decken danach, was noch offen ist - vor
  /// v0.20 aufgenommene haben ja keine Angaben.
  static List<int> nochFehlend(
    List<({String stelle, Angaben angaben, int anzahl})> zeilen,
    Iterable<({String stelle, Angaben angaben})> bestand,
  ) {
    final genau = <(String, Angaben), int>{}, frei = <String, int>{};
    for (final b in bestand) {
      final k = (b.stelle, b.angaben.mitTausch(false));
      genau[k] = (genau[k] ?? 0) + 1;
      frei[b.stelle] = (frei[b.stelle] ?? 0) + 1;
    }
    final offen = [for (final z in zeilen) z.anzahl];
    for (final nurGenau in [true, false]) {
      for (var i = 0; i < zeilen.length; i++) {
        final s = zeilen[i].stelle, k = (s, zeilen[i].angaben.mitTausch(false));
        final da = nurGenau ? genau[k] ?? 0 : frei[s] ?? 0;
        final n = da < offen[i] ? da : offen[i];
        if (n <= 0) continue;
        offen[i] -= n;
        frei[s] = frei[s]! - n;
        if (nurGenau) genau[k] = da - n;
      }
    }
    return offen;
  }

  /// Zeilen mit auffallend hoher Stueckzahl, zum Nachpruefen vor dem Uebernehmen.
  static List<String> mengenWarnungen(List<ImportRow> zeilen) {
    String nennen(List<ImportRow> l) => [
          ...l.take(3).map((z) => '${tausender(z.anzahl)}× ${z.card!.name} (Zeile ${z.zeile})'),
          if (l.length > 3) 'und ${tausender(l.length - 3)} weitere',
        ].join(', ');
    final viele = zeilen.where((z) => z.zugeordnet && z.anzahl >= auffaelligAb && z.anzahl < maxProZeile).toList();
    final gekappt = zeilen.where((z) => z.zugeordnet && z.anzahl >= maxProZeile).toList();
    return [
      if (viele.isNotEmpty) 'Hohe Stückzahl, bitte prüfen: ${nennen(viele)}.',
      if (gekappt.isNotEmpty) 'Mehr als ${tausender(maxProZeile)} Stück je Zeile übernimmt die App nicht: ${nennen(gekappt)}.',
    ];
  }

  // --- Sicherung -------------------------------------------------------------

  /// Der Zustand in einer Sicherungsdatei: entweder mit Umschlag (state) oder nackt.
  static Map _zustand(String text) {
    final map = jsonDecode(CsvReader.stripBom(text).trim());
    if (map is! Map) throw const FormatException('kein Objekt');
    final state = map['state'] is Map ? map['state'] as Map : map;
    if (state['scans'] is! List) throw const FormatException('keine Scans enthalten');
    return state;
  }

  /// Derselbe Zustand als Text fuer CollectionStore.importRaw. Null, wenn die Datei keine
  /// lesbare Sicherung ist.
  static String? zustandAusSicherung(String text) {
    try {
      return jsonEncode(_zustand(text));
    } catch (_) {
      return null;
    }
  }

  static ImportResult lesSicherung(String text, CardMatcher matcher, {Spiel spiel = Spiel.onePiece}) {
    try {
      final state = _zustand(text);

      // Jedes Spiel hat seine eigene Sammlung. Ohne Angabe ist es One Piece - so waren alle
      // Sicherungen, bevor es mehrere Spiele gab.
      final von = state['spiel'] is String ? state['spiel'] as String : Spiel.onePiece.id;
      if (von != spiel.id) {
        final name = Spiel.finde(von)?.kurz ?? 'einem anderen Spiel';
        return ImportResult(
          format: ImportFormat.sicherung,
          sicher: true,
          zeilen: const [],
          warnungen: ['Diese Sicherung gehört zu $name. Öffne $name und lies sie dort ein.'],
        );
      }

      final scans = (state['scans'] as List).whereType<Map>().toList();
      final zeilen = <ImportRow>[];
      final ordner = <String, String>{
        for (final f in (state['folders'] as List? ?? []).whereType<Map>())
          '${f['id']}': '${f['name']}',
      };

      // Fuer die Vorschau: je Karte eine Zeile mit Anzahl
      final gezaehlt = <(String, String?, Angaben), int>{};
      for (final s in scans) {
        final schluessel = ('${s['id']}', s['folder'] as String?, Angaben.fromJson(s));
        gezaehlt[schluessel] = (gezaehlt[schluessel] ?? 0) + 1;
      }

      gezaehlt.forEach((schluessel, anzahl) {
        final (id, folderId, angaben) = schluessel;
        zeilen.add(ImportRow(
          zeile: zeilen.length + 1,
          roh: id,
          card: matcher.byId(id),
          anzahl: anzahl,
          ordnerId: folderId,
          ordnerName: folderId == null ? null : ordner[folderId],
          angaben: angaben,
          hinweis: matcher.byId(id) == null ? 'im Katalog nicht gefunden' : null,
        ));
      });

      final warnungen = <String>[];
      final unbekannte = zeilen.where((z) => !z.zugeordnet).length;
      if (unbekannte > 0) {
        warnungen.add('$unbekannte Karten-Nummern kennt der Katalog nicht. '
            'Beim vollständigen Wiederherstellen bleiben sie trotzdem erhalten.');
      }

      return ImportResult(
        format: ImportFormat.sicherung,
        sicher: true,
        zeilen: zeilen,
        warnungen: warnungen,
        sicherungRoh: jsonEncode(state),
      );
    } catch (e) {
      return const ImportResult(
        format: ImportFormat.sicherung,
        sicher: true,
        zeilen: [],
        warnungen: ['Die Sicherungsdatei ließ sich nicht lesen.'],
      );
    }
  }

  // --- Eigene CSV ------------------------------------------------------------

  static ImportResult lesEigeneCsv(String text, CardMatcher matcher) {
    final zeilen = CsvReader.parse(text);
    if (zeilen.length < 2) {
      return const ImportResult(
        format: ImportFormat.eigeneCsv,
        sicher: true,
        zeilen: [],
        warnungen: ['Die Datei enthält keine Kartenzeilen.'],
      );
    }

    final index = CsvReader.headerIndex(zeilen.first);
    final spNummer = CsvReader.findColumn(index, ['kartennummer']);
    final spAnzahl = CsvReader.findColumn(index, ['anzahl', 'menge', 'quantity']);
    final spOrdner = CsvReader.findColumn(index, ['ordner']);
    final spOrdnerId = CsvReader.findColumn(index, ['ordner-id', 'ordnerid']);
    final spWahl = CsvReader.findColumn(index, ['preiswahl', 'preisversion']);
    final angaben = AngabenSpalten(index);

    final ergebnis = <ImportRow>[];
    for (var i = 1; i < zeilen.length; i++) {
      final z = zeilen[i];
      final roh = CsvReader.field(z, spNummer);
      if (roh.isEmpty) continue;

      final treffer = resolve(roh, matcher);
      ergebnis.add(ImportRow(
        zeile: i + 1,
        roh: roh,
        card: treffer.card,
        anzahl: menge(CsvReader.field(z, spAnzahl)),
        ordnerName: _oderNull(CsvReader.field(z, spOrdner)),
        ordnerId: _oderNull(CsvReader.field(z, spOrdnerId)),
        preiswahl: int.tryParse(CsvReader.field(z, spWahl)),
        angaben: angaben.lies(z),
        hinweis: treffer.hinweis,
      ));
    }

    return ImportResult(format: ImportFormat.eigeneCsv, sicher: true, zeilen: ergebnis, warnungen: angaben.warnungen);
  }

  // --- Cardmarket ------------------------------------------------------------

  static ImportResult _lesCardmarketCsv(String text, CardMatcher matcher, VersionsDaten? versionen) {
    final zeilen = CsvReader.parse(text);
    if (zeilen.length < 2) {
      return const ImportResult(
        format: ImportFormat.cardmarketCsv,
        sicher: true,
        zeilen: [],
        warnungen: ['Die Datei enthält keine Kartenzeilen.'],
      );
    }

    final index = CsvReader.headerIndex(zeilen.first);
    final spProdukt = CsvReader.findColumn(index, ['idproduct', 'id product', 'cardmarketid', 'cardmarket id']);
    final spName = CsvReader.findColumn(index, ['english name', 'local name', 'name', 'card name']);
    final spNummer = CsvReader.findColumn(index, ['cn', 'collector number', 'number']);
    final spAnzahl = CsvReader.findColumn(index, ['quantity', 'amount', 'anzahl', 'menge', 'count']);
    final spPlayset = CsvReader.findColumn(index, ['isplayset']);
    final angaben = AngabenSpalten(index);

    final ergebnis = <ImportRow>[];
    var playsets = 0;

    for (var i = 1; i < zeilen.length; i++) {
      final z = zeilen[i];
      final name = CsvReader.field(z, spName);
      final produktText = CsvReader.field(z, spProdukt);
      final nummer = CsvReader.field(z, spNummer);
      if (name.isEmpty && produktText.isEmpty && nummer.isEmpty) continue;

      var anzahl = menge(CsvReader.field(z, spAnzahl));
      final playset = CsvReader.field(z, spPlayset).toLowerCase();
      if (playset == 'true' || playset == '1' || playset == 'yes') {
        anzahl = begrenzt(anzahl * 4);
        playsets++;
      }

      OpCard? card;
      String? hinweis;
      int? wahl;

      // 1. Produktnummer trifft exakt die Druckvariante
      final produktId = int.tryParse(produktText);
      if (produktId != null) {
        // a) ueber alle Cardmarket-Versionen: Motiv der Version, und die Version selbst als Wahl
        final treffer = versionen?.findeProdukt(produktId);
        if (treffer != null) {
          final v = treffer.version;
          card = v.motive.map((m) => matcher.byId(motivIdVon(treffer.nummer, m))).whereType<OpCard>().firstOrNull ??
              matcher.byId(treffer.nummer);
          if (card != null && !v.istStandardFuer(card)) wahl = produktId;
        }
        // b) ueber die Produktnummer im Katalog
        card ??= matcher.byProductId(produktId);
      }

      // 2. Die Kartennummer in einer eigenen Spalte ("cn") oder in Klammern hinter dem Namen
      for (final (quelle, text) in [('die Nummer', nummer), ('den Namen', name)]) {
        if (card != null || text.isEmpty) continue;
        final treffer = resolve(text, matcher);
        card = treffer.card;
        if (card != null) {
          hinweis = card.alt ? 'über $quelle zugeordnet' : 'über $quelle zugeordnet, Normalversion angenommen';
        }
      }

      ergebnis.add(ImportRow(
        zeile: i + 1,
        roh: name.isNotEmpty ? name : (nummer.isNotEmpty ? nummer : produktText),
        card: card,
        anzahl: anzahl,
        preiswahl: wahl,
        angaben: angaben.lies(z),
        hinweis: hinweis,
      ));
    }

    final warnungen = <String>[
      'Deine eigenen Verkaufspreise werden nicht übernommen — dafür hat die App kein Feld.',
      ...angaben.warnungen,
    ];
    if (playsets > 0) {
      warnungen.add('$playsets Zeile(n) waren als Playset markiert und wurden vervierfacht.');
    }

    return ImportResult(
      format: ImportFormat.cardmarketCsv,
      sicher: true,
      zeilen: ergebnis,
      warnungen: warnungen,
    );
  }

  // --- Beliebige Tabelle -----------------------------------------------------

  static ImportResult _lesAllgemeineCsv(String text, CardMatcher matcher) {
    final zeilen = CsvReader.parse(text);
    final spalte = _nummernSpalte(zeilen);
    if (spalte == null) return _lesText(text, matcher);

    final index = CsvReader.headerIndex(zeilen.first);
    final spAnzahl =
        CsvReader.findColumn(index, ['anzahl', 'menge', 'quantity', 'amount', 'count', 'qty']);
    final angaben = AngabenSpalten(index);

    final ergebnis = <ImportRow>[];
    for (var i = 1; i < zeilen.length; i++) {
      final z = zeilen[i];
      final roh = CsvReader.field(z, spalte);
      if (roh.isEmpty) continue;
      final treffer = resolve(roh, matcher);
      ergebnis.add(ImportRow(
        zeile: i + 1,
        roh: roh,
        card: treffer.card,
        anzahl: menge(CsvReader.field(z, spAnzahl)),
        angaben: angaben.lies(z),
        hinweis: treffer.hinweis,
      ));
    }

    return ImportResult(
      format: ImportFormat.allgemeineCsv,
      sicher: false,
      zeilen: ergebnis,
      warnungen: ['Spalte "${zeilen.first[spalte]}" wurde als Kartennummer gelesen.', ...angaben.warnungen],
    );
  }

  // --- Freier Text -----------------------------------------------------------

  /// Erkennt einen Listeneintrag samt Stueckzahl.
  ///
  /// Die Stueckzahl steckt bewusst **im selben** Ausdruck: Stuende sie nicht drin,
  /// wuerde `4xOP01-001` als Kartennummer `xOP01-001` gelesen - das `x` waehre Teil
  /// des Praefixes, und die Karte waere nicht zu finden.
  ///
  /// Abgedeckt: `4xOP01-001`, `4x OP01-001`, `4 x OP01-001`, `OP01-001 x3`,
  /// `OP01-001 ×3` (das Mal-Zeichen kommt beim Kopieren von Webseiten staendig vor),
  /// `OP01-001 *3` sowie `OP01-001` allein. Die blanke Zahl davor (`3 OP01-001`)
  /// wird getrennt behandelt, siehe [_blankeMengeDavor].
  static final RegExp _nummerImText = RegExp(
    r'(?:(\d{1,9})\s*[xX×*]\s*)?'
    r'([A-Za-z]{1,5}[0-9]{0,2}\s*[-–—_.·]\s*[0-9]{1,3}'
    r'(?:[\s_-]*\(?(?:ALT[\s-]?ART|ALT)\)?)?)'
    r'(?:\s*[xX×*]\s*(\d{1,9}))?',
    caseSensitive: false,
  );

  /// Eine blanke Zahl zaehlt nur, wenn sie unmittelbar vor der Nummer steht.
  /// Zahlen sonstwo in der Zeile (Preise, Jahreszahlen) bleiben aussen vor.
  static final RegExp _blankeMengeDavor = RegExp(r'(?:^|[\s,;])(\d{1,5})\s+$');

  static ImportResult _lesText(String text, CardMatcher matcher) {
    final zeilen = const LineSplitter().convert(CsvReader.stripBom(text));
    final ergebnis = <ImportRow>[];
    var mitInlineMenge = 0;
    var nummernGesamt = 0;

    for (var i = 0; i < zeilen.length; i++) {
      final zeile = zeilen[i];
      if (zeile.trim().isEmpty) continue;

      var inDieserZeile = 0;
      for (final m in _nummerImText.allMatches(zeile)) {
        final roh = m.group(2)!;
        final mengeDavor = m.group(1);
        final mengeDanach = m.group(3);

        var anzahl = 1;
        if (mengeDavor != null) {
          anzahl = int.tryParse(mengeDavor) ?? 1;
          mitInlineMenge++;
        } else if (mengeDanach != null) {
          anzahl = int.tryParse(mengeDanach) ?? 1;
          mitInlineMenge++;
        } else {
          final blank = _blankeMengeDavor.firstMatch(zeile.substring(0, m.start));
          if (blank != null) anzahl = int.tryParse(blank.group(1)!) ?? 1;
        }
        if (anzahl <= 0) continue;

        final treffer = resolve(roh, matcher);
        ergebnis.add(ImportRow(
          zeile: i + 1,
          roh: roh.trim(),
          card: treffer.card,
          anzahl: begrenzt(anzahl),
          hinweis: treffer.hinweis,
        ));
        inDieserZeile++;
        nummernGesamt++;
      }

      // Zeile mit Text, aber ohne erkennbare Nummer: als Fehler ausweisen,
      // damit nichts unbemerkt verschwindet. Ueberschriften ausgenommen.
      if (inDieserZeile == 0 && !_istUeberschrift(zeile)) {
        ergebnis.add(ImportRow(zeile: i + 1, roh: zeile.trim()));
      }
    }

    // Nur ein Etikett fuer die Anzeige, kein eigener Weg
    final istDeck = mitInlineMenge >= 3 && nummernGesamt > 0;
    return ImportResult(
      format: ImportFormat.textListe,
      sicher: true,
      zeilen: ergebnis,
      warnungen: istDeck
          ? const ['Sieht nach einer Deckliste aus. Decklisten unterscheiden kein Alt-Art — '
              'solche Karten landen auf der Normalversion.']
          : const [],
    );
  }

  static final RegExp _ueberschrift = RegExp(
    r'^\s*(//|#|Leader|Character|Event|Stage|Don!!|Deck|Total|Summe)',
    caseSensitive: false,
  );

  static bool _istUeberschrift(String zeile) => _ueberschrift.hasMatch(zeile);

  // ---------------------------------------------------------------- Zuordnung

  /// Loest einen Text in eine Karte auf.
  ///
  /// Reihenfolge: erst die normalisierte Nummer (`OP1-1` -> `OP01-001`), dann die
  /// tolerante Erkennung aus [CardMatcher.findNumber], die auch OCR-typische
  /// Verwechslungen wie `OPO1-OO1` auffaengt.
  static ({OpCard? card, String? hinweis}) resolve(String roh, CardMatcher matcher) {
    // Eine exakte Karten-ID zuerst - "OP01-006-ALT2" aus der eigenen CSV waere sonst ueber
    // die Nummernerkennung zur Normalversion geworden
    final exakt = matcher.byId(roh.trim());
    if (exakt != null) return (card: exakt, hinweis: null);

    final (ohneAlt, altGewuenscht) = _trenneAlt(roh.trim());
    final norm = _normalisiere(ohneAlt);

    if (norm != null) {
      final kandidaten = altGewuenscht ? ['$norm-ALT', norm] : [norm, '$norm-ALT'];
      for (final k in kandidaten) {
        final c = matcher.byId(k);
        if (c == null) continue;
        return (card: c, hinweis: _hinweis(altGewuenscht, c, norm, ohneAlt));
      }
    }

    // Tolerante Suche. Akzeptiert nur real existierende IDs.
    final gefunden = matcher.findNumber(roh);
    if (gefunden != null) {
      final kandidaten =
          altGewuenscht ? ['$gefunden-ALT', gefunden] : [gefunden, '$gefunden-ALT'];
      for (final k in kandidaten) {
        final c = matcher.byId(k);
        if (c == null) continue;
        return (card: c, hinweis: 'als $gefunden gelesen');
      }
    }

    return (card: null, hinweis: null);
  }

  static String? _hinweis(bool altGewuenscht, OpCard card, String norm, String roh) {
    if (altGewuenscht && !card.alt) return 'keine Alt-Art im Katalog, Normalversion genommen';
    if (!altGewuenscht && card.alt) return 'es gibt nur die Alt-Art';
    if (norm.toUpperCase() != roh.trim().toUpperCase()) return 'als $norm gelesen';
    return null;
  }

  static final RegExp _altRe = RegExp(
    r'^(.*?)[\s_-]*\(?\s*(ALT[\s-]?ART|ALT)\s*\)?$',
    caseSensitive: false,
  );

  static (String, bool) _trenneAlt(String s) {
    final m = _altRe.firstMatch(s);
    if (m != null && m.group(1)!.trim().isNotEmpty) return (m.group(1)!.trim(), true);
    return (s, false);
  }

  static final RegExp _klammern = RegExp(r'^[\(\[\s]+|[\)\]\s]+$');
  static final RegExp _trenner = RegExp(r'[–—‒−_.·]');
  static final RegExp _umsMinus = RegExp(r'\s*-\s*');
  static final RegExp _aufbau = RegExp(r'^([A-Z]+)(\d*)-(\d+)$');

  /// `op1-1` -> `OP01-001`. Null, wenn der Text gar nicht wie eine Nummer aussieht.
  static String? _normalisiere(String s) {
    var t = s.toUpperCase().trim().replaceAll(_klammern, '');
    t = t.replaceAll(_trenner, '-').replaceAll(_umsMinus, '-');
    final m = _aufbau.firstMatch(t);
    if (m == null) return null;
    final prefix = m.group(1)!;
    final setNr = m.group(2)!;
    final kartenNr = m.group(3)!;
    if (kartenNr.length > 3) return null;
    final nummer = kartenNr.padLeft(3, '0');
    return setNr.isEmpty ? '$prefix-$nummer' : '$prefix${setNr.padLeft(2, '0')}-$nummer';
  }

  static int menge(String roh) {
    if (roh.isEmpty) return 1;
    final n = int.tryParse(roh.replaceAll(RegExp(r'[^\d]'), ''));
    if (n == null || n <= 0) return 1;
    return begrenzt(n);
  }

  static String? _oderNull(String s) => s.isEmpty ? null : s;
}
