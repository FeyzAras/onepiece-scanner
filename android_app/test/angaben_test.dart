import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/angaben_blatt.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hilfe/schrift.dart';

/// Sprache, Zustand und Tausch-Merker eines Exemplars: lesen, merken, aendern.
void main() {
  OpCard karte({bool jpOnly = false}) => OpCard(
      id: 'OP01-016', baseId: 'OP01-016', alt: false, name: 'Nami', rarity: 'R', cardType: 'CHARACTER', effect: '', jpOnly: jpOnly);

  group('Schreibweisen', () {
    test('Sprache: Code, deutscher und englischer Name, aufgedrucktes Kuerzel', () {
      for (final s in Sprache.values) {
        expect(Sprache.ausText(s.code), s);
        expect(Sprache.ausText(s.label), s);
        expect(Sprache.ausText(s.englisch.toUpperCase()), s);
      }
      expect(
        ['JP', 'KR', 'SP', 'CS', 'CT', 'S-Chinese', 'T-Chinese', 'zh_CN', 'Chinese Traditional', ' de '].map(Sprache.ausText),
        [Sprache.ja, Sprache.ko, Sprache.es, Sprache.zhs, Sprache.zht, Sprache.zhs, Sprache.zht, Sprache.zhs, Sprache.zht, Sprache.de],
      );
      expect([Sprache.ausText(''), Sprache.ausText('Klingonisch')], [null, null]);
    });

    test('Cardmarkets Sprachnummern', () {
      expect(['1', '3', '7', '11', '0', '12', 'x'].map(Sprache.ausCardmarketNummer),
          [Sprache.en, Sprache.de, Sprache.ja, Sprache.zht, null, null, null]);
    });

    test('Zustand: Cardmarkets Stufen und die amerikanische Skala', () {
      for (final z in Zustand.values) {
        expect(Zustand.ausText(z.code), z);
        expect(Zustand.ausText(z.label), z);
      }
      expect(
        ['near_mint', 'Near Mint Foil', 'Lightly Played', 'light_played', 'Moderately Played', 'Heavily Played', 'Damaged']
            .map(Zustand.ausText),
        [Zustand.nm, Zustand.nm, Zustand.ex, Zustand.lp, Zustand.gd, Zustand.pl, Zustand.po],
      );
      expect([Zustand.ausText(''), Zustand.ausText('PSA 10')], [null, null]);
    });

    test('jede Sprache steht je Spiel genau einmal zur Wahl', () {
      for (final s in Spiel.alle) {
        expect(Sprache.fuer(s).toSet(), hasLength(Sprache.values.length));
        expect(Sprache.fuer(s), hasLength(Sprache.values.length));
      }
      expect(Sprache.fuer(Spiel.finde('mtg')!).first, Sprache.de);
      expect(Sprache.fuer(Spiel.finde('op')!).first, Sprache.en);
    });
  });

  group('Neue Karten', () {
    const deutsch = Angaben(sprache: Sprache.de, zustand: Zustand.ex);

    test('die Vorgabe gilt, was es nur auf Japanisch gibt, ist japanisch', () {
      expect(deutsch.fuerNeue(karte()), deutsch);
      expect(deutsch.fuerNeue(karte(jpOnly: true)), const Angaben(sprache: Sprache.ja, zustand: Zustand.ex));
      expect(deutsch.mitTausch(true).fuerNeue(karte()).tausch, isFalse);
    });

    test('was sicher auf der Karte steht, schlaegt die Vorgabe', () {
      expect(deutsch.gelesen(Sprache.fr, sicher: true).sprache, Sprache.fr);
      expect(Angaben.leer.gelesen(Sprache.de, sicher: true).sprache, Sprache.de);
      expect(deutsch.gelesen(null, sicher: false), deutsch);
    });

    test('ein englischer Name widerlegt nur Deutsch', () {
      expect(deutsch.gelesen(Sprache.en, sicher: false).sprache, Sprache.en);
      expect(const Angaben(sprache: Sprache.it).gelesen(Sprache.en, sicher: false).sprache, Sprache.it);
      expect(Angaben.leer.gelesen(Sprache.en, sicher: false), Angaben.leer);
    });
  });

  group('Speichern', () {
    StoredScan scan([Angaben a = Angaben.leer]) =>
        StoredScan(cardId: 'OP01-016', folderId: 'default', how: 'number', at: DateTime(2026, 12, 27), angaben: a);

    test('ohne Angaben sieht ein Exemplar aus wie vor v0.20', () {
      expect(scan().toJson().keys, ['id', 'folder', 'how', 'at']);
      expect(StoredScan.fromJson({'id': 'OP01-016', 'at': 1})!.angaben, Angaben.leer);
    });

    test('Angaben ueberstehen Speichern und Laden, auch ueber den Verlauf', () {
      const a = Angaben(sprache: Sprache.zhs, zustand: Zustand.lp, tausch: true);
      final roh = jsonDecode(jsonEncode(scan(a).toJson())) as Map<String, dynamic>;
      expect((roh['spr'], roh['zst'], roh['tausch']), ('zhs', 'LP', true));
      expect(StoredScan.fromJson(roh)!.angaben, a);
      expect(scan(a).inOrdnern(['t']).angaben, a);
      final weg = GeloeschteKarte(scan: scan(a), ordnerName: 'Meine Sammlung', geloeschtAm: DateTime(2026, 12, 27));
      expect(GeloeschteKarte.fromJson(jsonDecode(jsonEncode(weg.toJson())) as Map<String, dynamic>)!.scan.angaben, a);
    });

    test('unbekannte Werte aus einer neueren Fassung stoeren nicht', () {
      expect(Angaben.fromJson({'spr': 'xx', 'zst': 7, 'tausch': 'ja'}), Angaben.leer);
    });

    test('die Vorgabe merkt sich jedes Spiel fuer sich', () async {
      SharedPreferences.setMockInitialValues({'angaben_vorgabe_v1_pkm': 'kaputt'});
      const a = Angaben(sprache: Sprache.de, zustand: Zustand.nm);
      await AngabenVorgabe.speichern(Spiel.magic, a);
      expect(await AngabenVorgabe.laden(Spiel.magic), a);
      expect(await AngabenVorgabe.laden(Spiel.lorcana), Angaben.leer);
      expect(await AngabenVorgabe.laden(Spiel.pokemon), Angaben.leer);
    });
  });

  test('Aenderung: was nicht angetippt ist, bleibt je Karte', () {
    const a = Angaben(sprache: Sprache.de, zustand: Zustand.gd, tausch: true);
    expect(const AngabenAenderung().auf(a), a);
    expect(const AngabenAenderung(zustand: (Zustand.nm,)).auf(a),
        const Angaben(sprache: Sprache.de, zustand: Zustand.nm, tausch: true));
    expect(const AngabenAenderung(sprache: (null,), tausch: false).auf(a), const Angaben(zustand: Zustand.gd));
  });

  group('Blatt', () {
    setUpAll(echteSchriftLaden);

    Future<AngabenErgebnis? Function()> oeffnen(
      WidgetTester tester,
      List<Angaben> bisher, {
      bool exemplare = false,
      double schrift = 1,
      String spiel = 'mtg',
    }) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = schrift;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      AngabenErgebnis? ergebnis;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => ergebnis = await AngabenBlatt.zeigen(context,
                  spiel: Spiel.finde(spiel)!,
                  titel: 'Eine Karte mit einem wirklich sehr langen Namen, der umbricht',
                  hinweis: 'Gilt für alles.',
                  bisher: bisher,
                  exemplare: exemplare),
              child: const Text('auf'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('auf'));
      await tester.pumpAndSettle();
      return () => ergebnis;
    }

    Future<void> tippe(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    bool gewaehlt(WidgetTester tester, String text) =>
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, text)).selected;

    testWidgets('verschiedene Angaben: nichts vorgewaehlt, nur Angetipptes aendert sich', (tester) async {
      final ergebnis = await oeffnen(tester, const [
        Angaben(sprache: Sprache.de, zustand: Zustand.nm),
        Angaben(sprache: Sprache.en, zustand: Zustand.nm),
      ]);
      expect(find.text('Sprache · verschieden, bleibt so'), findsOneWidget);
      expect(gewaehlt(tester, 'Deutsch'), isFalse);
      expect(gewaehlt(tester, 'NM'), isTrue);
      expect(find.textContaining('Near Mint:'), findsOneWidget);
      expect(find.text('Zum Tauschen'), findsNothing);
      await tippe(tester, 'EX');
      await tippe(tester, 'Übernehmen');
      final a = ergebnis()!.aenderung;
      expect((a.sprache, a.zustand, a.tausch), (null, (Zustand.ex,), null));
    });

    testWidgets('Angabe wegnehmen, Tauschen und nur fuer einige', (tester) async {
      final ergebnis = await oeffnen(tester, List.filled(3, const Angaben(sprache: Sprache.de)), exemplare: true);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ohne Angabe').first);
      await tester.pumpAndSettle();
      await tippe(tester, 'Zum Tauschen');
      await tester.ensureVisible(find.byTooltip('Eine weniger'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eine weniger'));
      await tester.pumpAndSettle();
      await tippe(tester, 'Übernehmen');
      final e = ergebnis()!;
      expect((e.aenderung.sprache, e.aenderung.zustand, e.aenderung.tausch), ((null,), null, true));
      expect((e.anzahl, e.entfernen), (2, false));
    });

    testWidgets('Entfernen meldet nur das, Zurueck aendert nichts', (tester) async {
      var ergebnis = await oeffnen(tester, const [Angaben.leer], exemplare: true);
      expect(find.textContaining('Für wie viele'), findsNothing);
      await tippe(tester, 'Entfernen');
      expect((ergebnis()!.entfernen, ergebnis()!.anzahl), (true, 1));
      ergebnis = await oeffnen(tester, const [Angaben.leer]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(ergebnis(), isNull);
    });

    testWidgets('passt auf 360 dp mit grosser Schrift', (tester) async {
      for (final spiel in ['op', 'mtg']) {
        await oeffnen(tester, List.filled(12, Angaben.leer), exemplare: true, schrift: 1.5, spiel: spiel);
        expect(tester.takeException(), isNull);
        await tippe(tester, 'Übernehmen');
      }
    });
  });
}
