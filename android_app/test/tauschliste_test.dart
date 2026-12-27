import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/tauschliste.dart';
import 'package:onepiece_scanner/tauschliste_view.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Die Tauschliste: was darauf steht, der verschickte Text und das Austragen.
void main() {
  OpCard karte(String id, String name) {
    final baseId = id.replaceAll('-ALT', '');
    return OpCard(id: id, baseId: baseId, alt: id != baseId, name: name, rarity: 'R', cardType: 'CHARACTER', effect: '');
  }

  final nami = karte('OP01-016', 'Nami');
  final zoro = karte('OP01-025-ALT', 'Roronoa Zoro');
  final luffy = karte('OP01-003', 'Luffy');
  final preise = {'OP01-016': 0.80, 'OP01-025-ALT': 25.5};
  double preis(OpCard k) => preise[k.id] ?? 0;

  const deutsch = Angaben(sprache: Sprache.de, zustand: Zustand.nm, tausch: true);
  const ohne = Angaben(tausch: true);
  CollectionEntry e(OpCard k, Angaben a, {String ordner = 'default'}) =>
      CollectionEntry(card: k, folderId: ordner, how: 'number', at: DateTime(2026, 12, 27), angaben: a);

  group('Inhalt', () {
    test('nur Markierte, gleiche zusammen - auch ueber Ordner hinweg, Teuerste zuerst', () {
      final p = Tauschliste.posten([
        e(nami, deutsch),
        e(nami, Angaben.leer),
        e(nami, deutsch, ordner: 't'),
        e(nami, ohne),
        e(luffy, ohne),
        e(zoro, ohne),
      ], preis);
      expect(p.map((x) => (x.karte.name, x.anzahl, x.angaben.kurz)),
          [('Roronoa Zoro', 1, ''), ('Nami', 2, 'Deutsch · NM'), ('Nami', 1, ''), ('Luffy', 1, '')]);
      expect(Tauschliste.anzahl(p), 5);
      expect(Tauschliste.wert(p), closeTo(25.5 + 3 * 0.80, 0.001));
    });

    test('Text zum Verschicken', () {
      final p = Tauschliste.posten([e(nami, deutsch), e(nami, deutsch), e(zoro, ohne), e(luffy, ohne)], preis);
      final text = Tauschliste.alsText(p, spiel: Spiel.finde('op')!, preisStand: '2026-12-27');
      expect(text.split('\n'), [
        'Tauschliste One Piece – 4 Karten, mindestens 27,10 €',
        '',
        '1× Roronoa Zoro (OP01-025 · ${zoro.motivName}) – 25,50 €',
        '2× Nami (OP01-016) · Deutsch · NM – je 0,80 €',
        '1× Luffy (OP01-003) – Preis offen',
        '',
        'Preise: Cardmarket-Trend vom 27.12.2026',
      ]);
    });

    test('ohne einen Preis steht auch keiner da', () {
      final p = Tauschliste.posten([e(luffy, ohne)], preis);
      expect(Tauschliste.alsText(p, spiel: Spiel.finde('op')!, preisStand: '2026-12-27'),
          'Tauschliste One Piece – 1 Karte\n\n1× Luffy (OP01-003) – Preis offen');
    });

    test('eine einzelne Karte ist nicht "zusammen"', () {
      final p = Tauschliste.posten([e(nami, ohne)], preis);
      expect(Tauschliste.alsText(p, spiel: Spiel.finde('op')!), startsWith('Tauschliste One Piece – 1 Karte, 0,80 €\n'));
    });

    test('andere Spiele: Set, Foil und bei deutschen Karten der deutsche Name', () {
      final k = musterKatalog('mtg');
      final p = Tauschliste.posten([e(k.karte('NEO-266-FOIL')!, deutsch), e(k.karte('LEA-161')!, ohne)], (_) => 2);
      final text = Tauschliste.alsText(p, spiel: Spiel.magic);
      expect(text, contains('1× Boseiju, die Überdauernde / Boseiju, Who Endures (Kamigawa: Neon Dynasty · NEO-266 · Foil) · Deutsch · NM – 2,00 €'));
      expect(text, contains('1× Lightning Bolt (Limited Edition Alpha · LEA-161) – 2,00 €'));
      expect(text, endsWith('Preise: Cardmarket-Trend'));
    });

    test('eine selbst gewaehlte Cardmarket-Ausgabe steht dabei', () {
      final p = Tauschliste.posten([e(nami, ohne)], preis, ausgabeVon: (k) => 'The Dominance of God');
      expect(p.single.druck, 'OP01-016 · The Dominance of God');
      expect(p.single.nur(1).ausgabe, 'The Dominance of God');
    });
  });

  group('Seite', () {
    setUpAll(echteSchriftLaden);

    late List<CollectionEntry> bestand;
    late ValueNotifier<int> stand;
    late List<List<CollectionEntry>> getauscht;

    Future<void> aufbauen(WidgetTester tester, List<CollectionEntry> eintraege, {double schrift = 1}) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = schrift;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      bestand = eintraege;
      stand = ValueNotifier(0);
      getauscht = [];
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: TauschlisteSeite(
          spiel: Spiel.finde('op')!,
          sammlung: () => bestand,
          stand: stand,
          preisVon: preis,
          preisStand: () => '2026-12-27',
          onGetauscht: (l) {
            getauscht.add(l);
            bestand = [for (final x in bestand) if (!l.contains(x)) x];
            stand.value++;
          },
          onNichtMehr: (l) {
            bestand = [for (final x in bestand) l.contains(x) ? x.mit(angaben: x.angaben.mitTausch(false)) : x];
            stand.value++;
          },
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('leer: erklaert, wie Karten auf die Liste kommen', (tester) async {
      await aufbauen(tester, [e(nami, Angaben.leer)]);
      expect(find.textContaining('So kommen Karten auf die Liste'), findsOneWidget);
      expect(find.text('Liste verschicken'), findsNothing);
    });

    testWidgets('eins von zweien getauscht: geht aus der Sammlung, das andere bleibt', (tester) async {
      final eins = e(nami, deutsch), zwei = e(nami, deutsch);
      await aufbauen(tester, [eins, zwei, e(zoro, ohne)]);
      expect(find.text('3 Karten'), findsOneWidget);
      expect(find.text('27,10 €'), findsOneWidget);
      await tippe(tester, find.text('2× Nami'));
      expect(find.text('2 Karten · 1,60 €'), findsOneWidget);
      expect(find.text('Liste verschicken'), findsNothing);
      await tippe(tester, find.byTooltip('Eine weniger'));
      expect(find.text('1 Karte · 0,80 €'), findsOneWidget);
      await tippe(tester, find.text('Getauscht'));
      expect(getauscht.single, [eins]);
      expect(find.text('2 Karten'), findsOneWidget);
      expect(find.text('Liste verschicken'), findsOneWidget, reason: 'die Auswahl ist beendet');

      // "Rückgängig" passiert ausserhalb der Seite - sie zieht trotzdem mit
      bestand = [eins, ...bestand];
      stand.value++;
      await tester.pumpAndSettle();
      expect(find.text('3 Karten'), findsOneWidget);
    });

    testWidgets('von der Liste nehmen laesst die Karte in der Sammlung', (tester) async {
      await aufbauen(tester, [e(nami, deutsch)]);
      await tippe(tester, find.text('Nami'));
      await tippe(tester, find.text('Von der Liste'));
      expect(getauscht, isEmpty);
      expect(bestand.single.angaben, const Angaben(sprache: Sprache.de, zustand: Zustand.nm));
      expect(find.textContaining('Noch keine Karten zum Tauschen'), findsOneWidget);
    });

    testWidgets('Kopieren legt die ganze Liste in die Zwischenablage', (tester) async {
      String? kopiert;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (ruf) async {
        if (ruf.method == 'Clipboard.setData') kopiert = (ruf.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await aufbauen(tester, [e(nami, deutsch), e(zoro, ohne)]);
      await tippe(tester, find.byTooltip('Liste kopieren'));
      expect(kopiert, startsWith('Tauschliste One Piece – 2 Karten, zusammen 26,30 €'));
      expect(find.text('Liste kopiert.'), findsOneWidget);
    });

    testWidgets('passt auf 360 dp mit grosser Schrift', (tester) async {
      final lang = karte('OP12-061', 'Donquixote Rosinante mit einem wirklich langen Namen');
      const viel = Angaben(sprache: Sprache.zhs, zustand: Zustand.nm, tausch: true);
      await aufbauen(tester, [for (var i = 0; i < 12; i++) e(lang, viel), e(nami, deutsch)], schrift: 1.5);
      await tippe(tester, find.textContaining('Donquixote'));
      expect(tester.takeException(), isNull);
      expect(find.text('Getauscht'), findsOneWidget);
    });
  });
}
