import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'angaben.dart';
import 'card_model.dart';
import 'card_versions.dart';
import 'collection_store.dart';
import 'collection_view.dart';
import 'druck_karte.dart';
import 'karten_katalog.dart';
import 'spiel.dart';
import 'widgets.dart' show kartenZahl, tausender;

/// Was beim Exportieren entsteht.
enum ExportFormat {
  /// Cardmarket-Produktnummer, Anzahl, Zustand, Sprache, Preis - eine Zeile je Angebot.
  cardmarket,

  /// Textzeilen wie "4x Nami OP01-016" zum Einfuegen in eine Cardmarket-Wunschliste.
  wunschliste,

  /// Die deutsche Tabelle fuer Excel (Semikolon, Dezimalkomma).
  tabelle,

  /// Die vollstaendige Sicherung (JSON). Immer die ganze Sammlung.
  sicherung,
}

/// In welcher Reihenfolge die Karten in einer Datei stehen. Die Sicherung behaelt ihre eigene.
enum ExportOrdnung {
  /// Seltenste zuerst, darin nach Set und Nummer.
  seltenheit('Nach Seltenheit'),

  /// Nach Set und Nummer.
  set('Nach Set');

  const ExportOrdnung(this.label);

  final String label;
}

extension ExportFormatInfo on ExportFormat {
  String get label => switch (this) {
        ExportFormat.cardmarket => 'Cardmarket-Datei (CSV)',
        ExportFormat.wunschliste => 'Cardmarket-Wunschliste (Text)',
        ExportFormat.tabelle => 'Tabelle für Excel (CSV)',
        ExportFormat.sicherung => 'Sicherung (JSON)',
      };

  /// Beschreibung fuer Spiele, in denen der Name die Karte bestimmt und nicht die Nummer.
  String beschreibungFuer(Spiel spiel) => this == ExportFormat.wunschliste && spiel.vieleAusgaben
      ? 'Zeilen wie „4x Kartenname" – auf Cardmarket unter Wants in eine Liste einfügen. Ohne Angabe der Ausgabe.'
      : beschreibung;

  String get beschreibung => switch (this) {
        ExportFormat.cardmarket => 'Mit Cardmarket-Produktnummer je Version, Anzahl, Zustand, Sprache '
            'und Trendpreis. Karten ohne Angabe gelten als NM und englisch. Für den Bestands-Upload '
            'über TCGPowerTools (Cardmarket-Partner) und zum Wiedereinlesen in diese App.',
        ExportFormat.wunschliste => 'Zeilen wie „4x Nami OP01-016" – auf Cardmarket unter Wants in eine '
            'Liste einfügen. Ohne Versionsangabe.',
        ExportFormat.tabelle => 'Alle Spalten auf Deutsch, öffnet sich direkt richtig in Excel. Die '
            'Überschriften stehen in der ersten Zeile, damit dort der Filter geht.',
        ExportFormat.sicherung => 'Alles, auch Ordner, Wunschliste und Decks. Immer die ganze Sammlung – '
            'nur diese Datei stellt alles verlustfrei wieder her.',
      };

  String get endung => switch (this) {
        ExportFormat.cardmarket => 'csv',
        ExportFormat.wunschliste => 'txt',
        ExportFormat.tabelle => 'csv',
        ExportFormat.sicherung => 'json',
      };

  String get mime => switch (this) {
        ExportFormat.cardmarket || ExportFormat.tabelle => 'text/csv',
        ExportFormat.wunschliste => 'text/plain',
        ExportFormat.sicherung => 'application/json',
      };

  /// Teil des Dateinamens, damit man die Dateien im Download-Ordner auseinanderhaelt.
  String get namensteil => switch (this) {
        ExportFormat.cardmarket => 'cardmarket',
        ExportFormat.wunschliste => 'wunschliste',
        ExportFormat.tabelle => 'tabelle',
        ExportFormat.sicherung => 'sicherung',
      };
}

/// Exportiert die Sammlung - zum Sichern, Weitergeben oder Auswerten.
///
/// Fuer den Teilen-Knopf im Update-Dialog entstehen zwei Dateien, die zusammen geteilt werden:
///
/// * `sammlung-TT-MM-JJJJ.csv` - zum Ansehen in Excel. Bewusst mit Semikolon getrennt
///   und Komma als Dezimalzeichen, damit Excel in deutscher Einstellung die Datei
///   direkt richtig oeffnet.
/// * `sammlung-TT-MM-JJJJ.json` - die eigentliche Sicherung. Sie enthaelt den
///   gespeicherten Zustand woertlich, also auch Ordner, Preisauswahl und Eintraege,
///   zu denen der Katalog keine Karte kennt. Nur diese Datei kann verlustfrei
///   wieder eingelesen werden.
class CollectionExport {
  static const _separator = ';';

  static const _columns = [
    'Kartennummer',
    'Name',
    'Set',
    'Seltenheit',
    'Kartentyp',
    'Farbe',
    'Anzahl',
    'Einzelpreis',
    'Gesamtpreis',
    'Ordner',
    'Sprache',
    'Zustand',
    'Zum Tauschen',
    'Auch in',
    'Erkannt über',
    'Zuletzt gescannt',
    'Preisstand',
    // Technische Spalten ganz rechts, damit links alles lesbar bleibt
    'Alt-Art',
    'Ordner-ID',
    'Preiswahl',
  ];

  /// Baut den CSV-Inhalt. Oeffentlich, damit er sich ohne Dateisystem testen laesst.
  ///
  /// [entries] muss die **vollstaendige** Sammlung sein, nicht die gerade angezeigte
  /// Auswahl. Frueher wurde die gefilterte Anzeigeliste uebergeben - wer etwas gesucht
  /// hatte, sicherte unbemerkt nur einen Teil.
  static String buildCsv({
    required List<CollectionEntry> entries,
    required double Function(OpCard card) priceOf,
    required String Function(String folderId) folderName,
    int? Function(OpCard card)? choiceOf,
    String? priceAsOf,
    Spiel spiel = Spiel.onePiece,
    ExportOrdnung ordnung = ExportOrdnung.seltenheit,
  }) {
    // Die Ueberschriften muessen in der ersten Zeile stehen, sonst findet sie der Filter in Excel
    // nicht. Bis v0.23 stand davor eine Hinweiszeile mit dem Preisstand - der Import liest beides.
    final buffer = StringBuffer()..writeln(_columns.join(_separator));
    final preisstand = switch (DateTime.tryParse(priceAsOf ?? '')) { null => priceAsOf ?? '', final d => _date(d) };

    for (final gruppe in _group(entries, ordnung)) {
      final card = gruppe.first.card;
      final anzahl = gruppe.length;
      final einzel = priceOf(card);
      final letzter = gruppe.map((e) => e.at).reduce((a, b) => a.isAfter(b) ? a : b);
      final wahl = choiceOf?.call(card);
      buffer.writeln([
        _escape(card.id),
        _escape(card.name),
        _escape(card.setCode),
        _escape(spiel.seltenheitName(card.rarity)),
        _escape(card.typText),
        _escape(card.color),
        anzahl.toString(),
        _money(einzel),
        _money(einzel * anzahl),
        _escape(folderName(gruppe.first.folderId)),
        gruppe.first.angaben.sprache?.label ?? '',
        gruppe.first.angaben.zustand?.code ?? '',
        gruppe.first.angaben.tausch ? 'ja' : '',
        _escape(gruppe.first.auchIn.map(folderName).join(', ')),
        _escape(_howLabel(gruppe.first.how)),
        _escape(_date(letzter)),
        _escape(preisstand),
        card.alt && !card.foil ? 'ja' : 'nein',
        _escape(gruppe.first.folderId),
        wahl?.toString() ?? '',
      ].join(_separator));
    }

    return buffer.toString();
  }

  /// Fasst zu einer Zeile zusammen, was wirklich gleich ist: gleiche Karte, gleiche
  /// Ordner, gleiche Erkennungsart, gleiche Angaben.
  ///
  /// Nur nach der Karten-ID zu gruppieren waere falsch - dieselbe Karte kann in
  /// mehreren Ordnern liegen, und beim Zusammenfassen wuerde ein Ordner verschwinden.
  static List<List<CollectionEntry>> _group(List<CollectionEntry> entries, ExportOrdnung ordnung) {
    final map = <(String, String, String, Angaben), List<CollectionEntry>>{};
    for (final e in entries) {
      map.putIfAbsent((e.card.id, e.ordner.join('\n'), e.how, e.angaben), () => []).add(e);
    }
    final reihe = _reihenfolge(ordnung);
    return map.values.toList()
      ..sort((a, b) {
        final k = reihe(a.first.card, b.first.card);
        return k != 0 ? k : a.first.folderId.compareTo(b.first.folderId);
      });
  }

  static int Function(OpCard a, OpCard b) _reihenfolge(ExportOrdnung ordnung) {
    final raenge = <String, int>{};
    int rang(OpCard k) => ordnung == ExportOrdnung.set ? 0 : raenge[k.rarity] ??= KartenKatalog.rang(k);
    return (a, b) {
      final r = rang(a).compareTo(rang(b));
      if (r != 0) return r;
      final n = KartenKatalog.nummernVergleich(a, b);
      return n != 0 ? n : a.id.compareTo(b.id);
    };
  }

  /// Die Sicherungsdatei. [rawState] ist der gespeicherte Zustand als JSON-Text -
  /// woertlich das, was auf dem Geraet liegt, damit die Sicherung gar nicht davon
  /// abweichen kann.
  static String buildBackupJson(String rawState, {DateTime? at}) {
    Object? state;
    try {
      state = jsonDecode(rawState);
    } catch (_) {
      // Lieber den Rohtext mitnehmen als die Sicherung scheitern lassen
      state = rawState;
    }
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'onepiece-scanner',
      'kind': 'collection-backup',
      'schema': 1,
      'exportedAt': (at ?? DateTime.now()).toUtc().toIso8601String(),
      'state': state,
    });
  }

  // ------------------------------------------------------------------ Cardmarket

  /// Spalten der Cardmarket-Datei.
  ///
  /// Cardmarket selbst nimmt von privaten Konten keine Datei an - der Massen-Upload in den
  /// Bestand laeuft ueber Partner wie TCGPowerTools. Deren Import erkennt ein Angebot an
  /// der Cardmarket-Produktnummer (`cardmarketId`) und verlangt dazu nur die Menge;
  /// Name, Ausgabe und Nummer sind lesbarer Zusammenhang und Rueckfall. Komma-getrennt,
  /// UTF-8 ohne BOM, Dezimalpunkt - so, wie es diese Werkzeuge erwarten.
  static const cardmarketSpalten = [
    'cardmarketId',
    'quantity',
    'name',
    'set',
    'cn',
    'condition',
    'language',
    'price',
    'comment',
  ];

  /// Eine Zeile je Cardmarket-Angebot: gleiche Produktnummer, Sprache und gleicher Zustand
  /// werden zusammengezaehlt, auch ueber Ordner hinweg - Cardmarket kennt keine Ordner.
  ///
  /// [versionVon] liefert die geltende Version einer Karte (vom Nutzer gewaehlt oder die
  /// automatische). Ohne Version bleibt die Produktnummer des Katalogs; fehlt auch die,
  /// steht die Karte mit Name und Nummer da, aber ohne `cardmarketId`.
  static String buildCardmarketCsv({
    required List<CollectionEntry> entries,
    required double Function(OpCard card) priceOf,
    required KartenVersion? Function(OpCard card) versionVon,
    Spiel spiel = Spiel.onePiece,
    ExportOrdnung ordnung = ExportOrdnung.seltenheit,
  }) {
    // Foil und normal teilen sich bei Magic meist eine Produktnummer - dann entscheidet isFoil
    final mitFoil = spiel.foilName != null;
    final zeilen =
        <String, ({OpCard card, KartenVersion? version, int? produkt, String sprache, String zustand, int anzahl})>{};
    for (final e in entries) {
      final card = e.card;
      final version = versionVon(card);
      final produkt = version?.idProduct ?? card.produktNr;
      final sprache = cardmarketSprache(card, version, e.angaben.sprache);
      final zustand = (e.angaben.zustand ?? Zustand.nm).code;
      final schluessel = '${produkt != null ? 'p$produkt|${_istFoil(card)}' : 'k${card.id}'}|$sprache|$zustand';
      final bisher = zeilen[schluessel];
      zeilen[schluessel] = (
        card: bisher?.card ?? card,
        version: bisher?.version ?? version,
        produkt: produkt,
        sprache: sprache,
        zustand: zustand,
        anzahl: (bisher?.anzahl ?? 0) + 1,
      );
    }

    final reihe = _reihenfolge(ordnung);
    final sortiert = zeilen.values.toList()
      ..sort((a, b) {
        final k = reihe(a.card, b.card);
        return k != 0 ? k : '${a.sprache} ${a.zustand}'.compareTo('${b.sprache} ${b.zustand}');
      });

    final buffer = StringBuffer()..writeln([...cardmarketSpalten, if (mitFoil) 'isFoil'].join(','));
    for (final z in sortiert) {
      final preis = priceOf(z.card);
      buffer.writeln([
        z.produkt?.toString() ?? '',
        '${z.anzahl}',
        _komma(z.card.name),
        _komma(z.version == null && !spiel.istOnePiece ? (z.card.produkt ?? '') : cardmarketAusgabe(z.version)),
        _komma(z.card is DruckKarte && spiel.vieleAusgaben ? (z.card as DruckKarte).nr : z.card.baseId),
        z.zustand,
        z.sprache,
        preis > 0 ? preis.toStringAsFixed(2) : '',
        '',
        if (mitFoil) '${_istFoil(z.card)}',
      ].join(','));
    }
    return buffer.toString();
  }

  static bool _istFoil(OpCard card) => card.foil || (card is DruckKarte && card.fassungen == 2);

  /// Japanische Drucke fuehrt Cardmarket in eigenen Ausgaben "(Non-English)". Die
  /// "(Asia Region Legal)"-Auflage ist englisch. [eigene] ist die Angabe des Nutzers; nur
  /// "Englisch" kann bei einer solchen Ausgabe nicht stimmen.
  static String cardmarketSprache(OpCard card, KartenVersion? version, [Sprache? eigene]) {
    if (card.jpOnly || nichtEnglisch(version)) {
      return (eigene == null || eigene == Sprache.en ? Sprache.ja : eigene).englisch;
    }
    return (eigene ?? Sprache.en).englisch;
  }

  static bool nichtEnglisch(KartenVersion? version) => version?.ausgabe.contains('Non-English') ?? false;

  /// Name der Cardmarket-Ausgabe - aber nur, wenn er echt ist. Die Datenaufbereitung
  /// erfindet fuer gemischte Promo-Ausgaben Hilfsnamen ("Promo-Sammlung", "Sonderausgabe
  /// OP12", "Promos · Nr. 5262"); die wuerden einen Import, der nach Namen sucht, nur
  /// in die Irre fuehren. Die Produktnummer bleibt ja stehen.
  static String cardmarketAusgabe(KartenVersion? version) {
    if (version == null) return '';
    var name = version.ausgabe.replaceAll(RegExp(r' · Nr\. \d+$'), '');
    if (name.startsWith('Sonderausgabe') || name.startsWith('Promo-Sammlung') || name.startsWith('Cardmarket-Ausgabe')) {
      name = '';
    }
    return name;
  }

  /// Textliste fuer eine Cardmarket-Wunschliste: "4x Nami OP01-016", je Nummer eine Zeile.
  ///
  /// Motive derselben Nummer werden zusammengezaehlt - die Zeile kann keine Version
  /// angeben. Klammern im Namen werden zu Leerzeichen: Cardmarket liest "(...)" als
  /// Versionsangabe, "Mr.3(Galdino)" wuerde sonst nicht gefunden.
  ///
  /// Bei Magic, Pokémon und Lorcana steht nur der Name da: Die Nummer waere die eines
  /// einzelnen Drucks, und die kennt Cardmarket nicht.
  ///
  /// Eine Karte in mehreren Seltenheiten steht dort, wo ihre seltenste steht.
  static String buildWunschliste(
    List<CollectionEntry> entries, {
    Spiel spiel = Spiel.onePiece,
    ExportOrdnung ordnung = ExportOrdnung.seltenheit,
  }) {
    final zeilen = <String, int>{}, namen = <String, String>{};
    for (final k in [for (final e in entries) e.card]..sort(_reihenfolge(ordnung))) {
      final nummer = k.baseId.toUpperCase();
      zeilen.update(spiel.vieleAusgaben ? k.name : nummer, (n) => n + 1, ifAbsent: () => 1);
      if (!spiel.vieleAusgaben) namen.putIfAbsent(nummer, () => _ohneKlammern(k.name));
    }
    return [for (final z in zeilen.entries) ['${z.value}x', ?namen[z.key], z.key].join(' ')].join('\n');
  }

  static String _ohneKlammern(String name) =>
      name.replaceAll(RegExp(r'[()]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Komma-CSV: quoten, wenn Komma, Anfuehrungszeichen oder Zeilenumbruch drinstehen.
  static String _komma(String value) {
    if (!value.contains(',') && !value.contains('"') && !value.contains('\n')) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  /// Dateiname ohne Endung: "onepiece-sammlung-cardmarket-2026-12-19" oder mit Ordnername.
  static String dateiname(ExportFormat format, {String? ordnerName, DateTime? am, Spiel spiel = Spiel.onePiece}) {
    final d = am ?? DateTime.now();
    final datum = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final umfang = ordnerName == null ? 'sammlung' : _kurzname(ordnerName);
    return '${spiel.dateiName}-$umfang-${format.namensteil}-$datum.${format.endung}';
  }

  /// Ordnername als Teil eines Dateinamens: klein, Umlaute ausgeschrieben, nur a-z, 0-9, "-".
  static String _kurzname(String name) {
    var s = name.toLowerCase()
        .replaceAll('ä', 'ae')
        .replaceAll('ö', 'oe')
        .replaceAll('ü', 'ue')
        .replaceAll('ß', 'ss')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (s.length > 40) s = s.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
    return s.isEmpty ? 'ordner' : s;
  }

  /// Schreibt beide Dateien und oeffnet den Teilen-Dialog des Geraets.
  static Future<void> share({
    required List<CollectionEntry> entries,
    required double Function(OpCard card) priceOf,
    required String Function(String folderId) folderName,
    int? Function(OpCard card)? choiceOf,
    String? priceAsOf,
    Spiel spiel = Spiel.onePiece,
  }) async {
    final csv = buildCsv(
      entries: entries,
      priceOf: priceOf,
      folderName: folderName,
      choiceOf: choiceOf,
      priceAsOf: priceAsOf,
      spiel: spiel,
    );

    final dir = await getTemporaryDirectory();
    final stamp = _date(DateTime.now()).replaceAll('.', '-');

    final vorn = spiel.istOnePiece ? 'sammlung' : '${spiel.dateiName}-sammlung';
    final csvDatei = File('${dir.path}/$vorn-$stamp.csv');
    // BOM, damit Excel die Umlaute richtig anzeigt
    await csvDatei.writeAsString('﻿$csv');

    final dateien = <XFile>[XFile(csvDatei.path, mimeType: 'text/csv')];

    final roh = await CollectionStore.exportRaw(spiel: spiel);
    if (roh != null && roh.isNotEmpty) {
      final jsonDatei = File('${dir.path}/$vorn-$stamp.json');
      await jsonDatei.writeAsString(buildBackupJson(roh));
      dateien.add(XFile(jsonDatei.path, mimeType: 'application/json'));
    }

    final verschiedene = _group(entries, ExportOrdnung.set).length;
    await SharePlus.instance.share(
      ShareParams(
        files: dateien,
        subject: '${spiel.kurz} Sammlung',
        text: 'Sammlung: ${kartenZahl(entries.length)}, ${tausender(verschiedene)} verschiedene. '
            'Die JSON-Datei ist die Sicherung zum Wiedereinlesen.',
      ),
    );
  }

  /// Teilt die Sicherungen aller Spiele, eine Datei je Spiel. Fuer den Fall, dass Android ein
  /// Update ablehnt und die App neu installiert werden muss.
  static Future<void> sicherungenTeilen() async {
    final dir = await getTemporaryDirectory();
    final stamp = _date(DateTime.now()).replaceAll('.', '-');
    final dateien = <XFile>[];
    for (final spiel in Spiel.alle) {
      final roh = await CollectionStore.exportRaw(spiel: spiel);
      if (roh == null || roh.isEmpty) continue;
      final datei = File('${dir.path}/${spiel.dateiName}-sammlung-$stamp.json');
      await datei.writeAsString(buildBackupJson(roh));
      dateien.add(XFile(datei.path, mimeType: 'application/json'));
    }
    if (dateien.isEmpty) throw const FileSystemException('noch keine Sammlung gespeichert');
    await SharePlus.instance.share(ShareParams(
      files: dateien,
      subject: 'Sammlungen',
      text: 'Sicherung der Sammlungen aus der App $appName, eine Datei je Spiel.',
    ));
  }

  static String _howLabel(String how) => switch (how) {
        'number+name' => 'Nummer + Name',
        'import' => 'Importiert',
        'manual' => 'Von Hand',
        'name' => 'Name',
        _ => 'Nummer',
      };

  static String _money(double value) => value.toStringAsFixed(2).replaceAll('.', ',');

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  /// Felder mit Trennzeichen, Anfuehrungszeichen oder Zeilenumbruch muessen gequotet werden.
  static String _escape(String value) {
    if (!value.contains(_separator) && !value.contains('"') && !value.contains('\n')) {
      return value;
    }
    return '"${value.replaceAll('"', '""')}"';
  }
}
