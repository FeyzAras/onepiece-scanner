import 'dart:convert';

import 'card_matcher.dart';
import 'card_model.dart';
import 'card_versions.dart';
import 'collection_import.dart';
import 'csv_reader.dart';
import 'druck_karte.dart';
import 'final_fantasy.dart';
import 'spiel_decks.dart';

/// Listen fuer Magic, Pokémon, Lorcana, Fusion World und Final Fantasy einlesen.
///
/// Anders als bei One Piece steht dort selten eine eindeutige Nummer in der Liste, sondern
/// "4 Lightning Bolt" oder eine Tabelle mit Name, Set und Sammlernummer. Fehlt die Ausgabe,
/// nimmt der Import die neueste und sagt das dazu.
class SpielImport {
  static const _spName = ['name', 'card name', 'card', 'english name', 'kartenname', 'karte', 'product name', 'local name'];
  static const _spNummer = [
    'collector number',
    'card number',
    'collector_number',
    'cn',
    'number',
    'nummer',
    'kartennummer',
    'no.',
    '#',
  ];
  static const _spSetCode = ['set code', 'edition code', 'set_code', 'expansion code', 'exp.', 'setcode', 'code'];
  static const _spSet = ['set', 'edition', 'set name', 'exp. name', 'expansion', 'edition name', 'ausgabe'];
  static const _spAnzahl = ['quantity', 'count', 'amount', 'anzahl', 'menge', 'qty', 'total quantity'];
  static const _spFoil = ['isfoil', 'foil', 'finish', 'printing', 'version'];
  static const _spProdukt = ['idproduct', 'id product', 'cardmarketid', 'cardmarket id'];

  /// Raet das Format, siehe [CollectionImport.detect].
  static (ImportFormat, bool) detect(String text) {
    final roh = CsvReader.stripBom(text).trim();
    if (roh.isEmpty) return (ImportFormat.unbekannt, true);
    if (roh.startsWith('{')) {
      final (format, sicher) = CollectionImport.detect(roh);
      if (format == ImportFormat.sicherung) return (format, sicher);
    }
    final zeilen = CsvReader.parse(roh);
    if (zeilen.length >= 2 && zeilen.first.length >= 2) {
      final index = CsvReader.headerIndex(zeilen.first);
      if (index.containsKey('kartennummer') && index.containsKey('ordner-id')) return (ImportFormat.eigeneCsv, true);
      if (CsvReader.findColumn(index, _spProdukt) != null) return (ImportFormat.cardmarketCsv, true);
      final hatName = CsvReader.findColumn(index, _spName) != null;
      final hatMehr = CsvReader.findColumn(index, _spAnzahl) != null ||
          CsvReader.findColumn(index, _spSet) != null ||
          CsvReader.findColumn(index, _spSetCode) != null ||
          CsvReader.findColumn(index, _spNummer) != null;
      if (hatName && hatMehr) return (ImportFormat.allgemeineCsv, true);
    }
    return (ImportFormat.textListe, true);
  }

  static ImportResult read(
    String text, {
    required SpielKatalog katalog,
    required CardMatcher matcher,
    ImportFormat? alsFormat,
    VersionsDaten? versionen,
  }) {
    final erkannt = detect(text);
    final format = alsFormat ?? erkannt.$1;
    final ergebnis = switch (format) {
      ImportFormat.sicherung => CollectionImport.lesSicherung(text, matcher, spiel: katalog.spiel),
      ImportFormat.eigeneCsv => CollectionImport.lesEigeneCsv(text, matcher),
      ImportFormat.cardmarketCsv || ImportFormat.allgemeineCsv => _tabelle(text, katalog, format, versionen),
      ImportFormat.textListe => _liste(text, katalog),
      ImportFormat.unbekannt => const ImportResult(
          format: ImportFormat.unbekannt,
          sicher: true,
          zeilen: [],
          warnungen: ['In dieser Datei steht keine Karte.'],
        ),
    };
    final geraten = ergebnis.zeilen.where((z) => z.hinweis == _neueste).length;
    return ImportResult(
      format: format,
      sicher: alsFormat != null || erkannt.$2,
      zeilen: ergebnis.zeilen,
      warnungen: [
        ...ergebnis.warnungen,
        if (geraten > 0)
          'Bei $geraten Zeile(n) steht keine Ausgabe dabei. Übernommen wird die neueste – '
              'in der Sammlung kannst du sie je Karte ändern.',
        ...CollectionImport.mengenWarnungen(ergebnis.zeilen),
      ],
      sicherungRoh: ergebnis.sicherungRoh,
    );
  }

  static const _neueste = 'neueste Ausgabe angenommen';

  static int _anzahl(String roh) => roh.isEmpty ? 1 : CollectionImport.menge(roh);

  // ------------------------------------------------------------------------ Tabellen

  static ImportResult _tabelle(String text, SpielKatalog katalog, ImportFormat format, VersionsDaten? versionen) {
    final zeilen = CsvReader.parse(text);
    final index = zeilen.isEmpty ? const <String, int>{} : CsvReader.headerIndex(zeilen.first);
    final spName = CsvReader.findColumn(index, _spName),
        spNummer = CsvReader.findColumn(index, _spNummer),
        spSetCode = CsvReader.findColumn(index, _spSetCode),
        spSet = CsvReader.findColumn(index, _spSet),
        spAnzahl = CsvReader.findColumn(index, _spAnzahl),
        spFoil = CsvReader.findColumn(index, _spFoil),
        spProdukt = CsvReader.findColumn(index, _spProdukt),
        spPlayset = CsvReader.findColumn(index, ['isplayset']);
    final angaben = AngabenSpalten(index);

    final aus = <ImportRow>[];
    for (var i = 1; i < zeilen.length; i++) {
      final z = zeilen[i];
      final name = CsvReader.field(z, spName);
      final nummer = CsvReader.field(z, spNummer);
      final produkt = int.tryParse(CsvReader.field(z, spProdukt));
      if (name.isEmpty && nummer.isEmpty && produkt == null) continue;

      var anzahl = _anzahl(CsvReader.field(z, spAnzahl));
      if (_ja(CsvReader.field(z, spPlayset))) anzahl *= katalog.spiel.id == 'ff' ? 3 : 4;
      final foil = _istFoil(CsvReader.field(z, spFoil));

      DruckKarte? karte;
      String? hinweis;
      int? wahl;
      if (produkt != null) {
        // Fusion World: Cardmarkets Versionen einer Nummer wie bei One Piece
        final treffer = versionen?.findeProdukt(produkt);
        if (treffer != null) {
          karte = treffer.version.motive.map((m) => katalog.karte(motivIdVon(treffer.nummer, m))).nonNulls.firstOrNull ??
              katalog.karte(treffer.nummer);
          if (karte != null && !treffer.version.istStandardFuer(karte)) wahl = produkt;
        }
        karte ??= katalog.produkt(produkt);
      }
      if (karte == null) {
        final set = _set(katalog, CsvReader.field(z, spSetCode)) ?? _set(katalog, CsvReader.field(z, spSet));
        (karte, hinweis) = _suche(katalog, name: name, set: set, nummer: nummer);
      }
      if (karte != null && foil && !karte.foil) karte = katalog.foilVon(karte) ?? karte;

      aus.add(ImportRow(
        zeile: i + 1,
        roh: name.isNotEmpty ? name : (nummer.isNotEmpty ? nummer : '$produkt'),
        card: karte,
        anzahl: anzahl > CollectionImport.maxProZeile ? CollectionImport.maxProZeile : anzahl,
        preiswahl: wahl,
        angaben: angaben.lies(z),
        hinweis: karte == null ? null : hinweis,
      ));
    }
    return ImportResult(
      format: format,
      sicher: true,
      zeilen: aus,
      warnungen: ['Eigene Preise werden nicht übernommen — dafür hat die App kein Feld.', ...angaben.warnungen],
    );
  }

  static bool _ja(String s) => const {'true', '1', 'yes', 'ja', 'x'}.contains(s.toLowerCase());

  static bool _istFoil(String s) {
    final t = s.toLowerCase();
    if (_ja(t)) return true;
    return (t.contains('foil') && !t.contains('non') && !t.contains('nicht')) || t.contains('etched') || t.contains('reverse');
  }

  static SpielSet? _set(SpielKatalog katalog, String text) {
    if (text.isEmpty) return null;
    final gross = text.trim().toUpperCase();
    final genau = katalog.jeCode[gross];
    if (genau != null) return genau;
    final name = falte(text);
    for (final s in katalog.sets) {
      if (s.kuerzel.toUpperCase() == gross || falte(s.name) == name) return s;
    }
    return null;
  }

  static (DruckKarte?, String?) _suche(SpielKatalog katalog, {required String name, SpielSet? set, required String nummer}) {
    if (katalog.spiel.id == 'ff') {
      final k = FfNummern.finde('$nummer $name', katalog);
      if (k != null) return (k, null);
    }
    if (set != null && nummer.isNotEmpty) {
      // "080/198" -> "080"
      final treffer = set.aufgedruckt(nummer.split('/').first.trim());
      final gefaltet = falte(name);
      bool heisst(DruckKarte k) =>
          k.karte.suchName.contains(gefaltet) || falte(k.name.split(' // ').first) == falte(name.split('//').first);
      final passend = gefaltet.isEmpty ? treffer : treffer.where(heisst).toList();
      if (passend.isNotEmpty) return (passend.first, null);
    }
    final genau = nummer.isEmpty ? null : katalog.karte(nummer);
    if (genau != null) return (genau, null);
    if (name.isEmpty) return (null, null);
    final spielkarte = katalog.zumNamen(name);
    if (set != null && spielkarte != null) {
      final imSet = spielkarte.drucke.where((d) => d.set == set).firstOrNull;
      if (imSet != null) return (imSet, nummer.isEmpty ? null : 'über den Namen zugeordnet');
    }
    final k = SpielDeckText.finde(name, katalog);
    return (k, k == null || k.karte.drucke.length == 1 ? null : _neueste);
  }

  // ------------------------------------------------------------------------ Text

  static final _zeileRe = RegExp(r'^(\d{1,4})\s*[xX×]?\s+(.+)$|^(\d{1,4})\s*[xX×]\s*(.+)$');
  static final _hintenRe = RegExp(r'^(.+?)\s+[xX×]\s?(\d{1,4})$');
  static final _foilRe = RegExp(r'\s*\*(?:F|E)\*|\s*\(foil\)', caseSensitive: false);

  static ImportResult _liste(String text, SpielKatalog katalog) {
    final aus = <ImportRow>[];
    var nr = 0;
    for (final roh in const LineSplitter().convert(CsvReader.stripBom(text))) {
      nr++;
      final zeile = roh.trim();
      if (zeile.isEmpty || zeile.startsWith('#') || zeile.startsWith('//')) continue;
      var anzahl = 1;
      var rest = zeile;
      final m = _zeileRe.firstMatch(zeile);
      if (m != null) {
        anzahl = int.parse(m.group(1) ?? m.group(3)!);
        rest = m.group(2) ?? m.group(4)!;
      } else if (_hintenRe.firstMatch(zeile) case final h?) {
        rest = h.group(1)!;
        anzahl = int.parse(h.group(2)!);
      }
      if (anzahl < 1) continue;
      final foil = _foilRe.hasMatch(rest);
      rest = rest.replaceAll(_foilRe, '').trim();

      var karte = SpielDeckText.finde(rest, katalog);
      if (karte == null) {
        // Ueberschriften wie "Deck" oder "Sideboard" sind keine Fehler
        if (m == null && SpielDeckText.istAbschnitt(zeile)) continue;
        aus.add(ImportRow(zeile: nr, roh: zeile));
        continue;
      }
      final nurName = falte(rest) == falte(karte.name) || (karte.nameDe != null && falte(rest) == falte(karte.nameDe!));
      if (foil) karte = katalog.foilVon(karte) ?? karte;
      aus.add(ImportRow(
        zeile: nr,
        roh: zeile,
        card: karte,
        anzahl: anzahl > CollectionImport.maxProZeile ? CollectionImport.maxProZeile : anzahl,
        hinweis: nurName && karte.karte.drucke.length > 1 ? _neueste : null,
      ));
    }
    return ImportResult(format: ImportFormat.textListe, sicher: true, zeilen: aus);
  }
}
