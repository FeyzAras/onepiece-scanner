import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/overview_view.dart';
import 'package:onepiece_scanner/set_progress.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/wishlist.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Master-Set: jedes Motiv und jede Foil-Fassung einzeln. Kamigawa im Muster hat 266 (normal und
/// Foil), 302 (nur normal) und 412 (Schaukasten, nur Foil) - zusammen vier Stueck.
void main() {
  SetFortschritt set(String spiel, String code, Set<String> besessen, {double Function(OpCard k)? preis}) {
    final katalog = musterKatalog(spiel);
    return SetProgress.berechnen(
      katalog: katalog.karten,
      besessen: besessen,
      preisVon: preis ?? (k) => musterPreise[spiel]![k.id] ?? 0,
      infos: SetInfo.ausKatalog(katalog),
    ).firstWhere((s) => s.code == code);
  }

  List<(String, SetTeil)> offen(SetFortschritt s) => [for (final f in s.masterFehlend) (f.karte.id, f.teil)];

  test('Was das Master-Set mehr hat, passt mitten in den Satz', () {
    expect([for (final s in Spiel.alle) s.masterZusatz], [
      'Alt-Arts',
      'weitere Motive und Foil',
      'geheime Karten und Reverse Holo',
      'Sonderkarten und Foil',
      'Parallelen',
      'Full Arts und Foil',
    ]);
  });

  group('Rechnung', () {
    test('ohne Karten fehlt jede Fassung, guenstigste zuerst', () {
      final s = set('mtg', 'NEO', {});
      expect((s.grundGesamt, s.masterGesamt, s.masterBesessen), (2, 4, 0));
      expect(offen(s), [
        ('NEO-302', SetTeil.grund),
        ('NEO-266', SetTeil.grund),
        ('NEO-266-FOIL', SetTeil.foil),
        ('NEO-412', SetTeil.extra),
      ]);
    });

    test('nur als Foil da: im normalen Set reicht das, im Master-Set fehlt die normale', () {
      final s = set('mtg', 'NEO', {'NEO-266-FOIL', 'NEO-302'});
      expect(s.komplett, isTrue);
      expect((s.masterBesessen, s.masterKomplett), (2, false));
      expect(offen(s), [('NEO-266', SetTeil.grund), ('NEO-412', SetTeil.extra)]);
    });

    test('beide Fassungen zaehlen beide', () {
      final s = set('mtg', 'NEO', {'NEO-266', 'NEO-266-FOIL', 'NEO-302', 'NEO-412'});
      expect((s.masterBesessen, s.masterKomplett), (4, true));
      expect(s.masterFehlend, isEmpty);
    });

    test('Full Art: Motiv und seine Foil zaehlen getrennt', () {
      final s = set('ff', '30', {'30-001-ALT-FOIL'});
      expect((s.grundGesamt, s.grundBesessen, s.masterGesamt, s.masterBesessen), (2, 0, 6, 1));
      expect(offen(s).where((x) => x.$1.startsWith('30-001')), [
        ('30-001', SetTeil.grund),
        ('30-001-FOIL', SetTeil.foil),
        ('30-001-ALT', SetTeil.extra),
      ]);
    });

    test('Zahl der fehlenden passt in jedem Set zur Anzeige', () {
      for (final spiel in ['mtg', 'pkm', 'lor', 'fw', 'ff']) {
        final katalog = musterKatalog(spiel);
        final besessen = {for (final (i, k) in katalog.karten.indexed) if (i.isEven) k.id, ...musterPreise[spiel]!.keys.take(2)};
        for (final s in SetProgress.berechnen(katalog: katalog.karten, besessen: besessen, preisVon: (_) => 1)) {
          expect(s.masterFehlend.length, s.masterGesamt - s.masterBesessen, reason: '$spiel ${s.code}');
          expect(s.fehlend.length, s.grundGesamt - s.grundBesessen, reason: '$spiel ${s.code}');
          expect(s.masterFehlend.map((f) => f.karte.id).toSet(), hasLength(s.masterFehlend.length));
        }
      }
    });

    test('One Piece: Parallelen gehoeren zum Master-Set, Foil gibt es nicht', () {
      OpCard karte(String id) => OpCard(
          id: id, baseId: id.replaceAll('-ALT', ''), alt: id.endsWith('-ALT'), name: id, rarity: 'R', cardType: 'CHARACTER', effect: '');
      final s = SetProgress.berechnen(
        katalog: [karte('OP01-001'), karte('OP01-001-ALT'), karte('ST01-001')],
        besessen: {'OP01-001'},
        preisVon: (_) => 1,
      );
      expect((s[0].hatMaster, s[0].masterGesamt, s[0].masterBesessen), (true, 2, 1));
      expect(s[1].hatMaster, isFalse, reason: 'ohne weitere Motive ist das Master-Set das Set');
    });

    test('Karten ohne Preis stehen hinten - sie sind nicht umsonst', () {
      final s = set('mtg', 'NEO', {}, preis: (k) => k.id == 'NEO-302' ? 0 : 5);
      expect(s.fehlend.map((k) => k.id), ['NEO-266', 'NEO-302']);
      expect(offen(s).last.$1, 'NEO-302');
    });
  });

  test('Wunschliste: die Foil eines Motivs hakt zuerst dieses Motiv ab', () {
    final foil = musterKatalog('ff').karte('30-001-ALT-FOIL')!;
    final w = Wunschliste()..laden(const {'30-001': 1, '30-001-ALT': 1});
    expect(w.abhaken(foil), '30-001-ALT');
    expect(w.abhaken(foil), '30-001');
    expect(w.abhaken(foil), isNull);
    w.laden(const {'30-001-FOIL': 1});
    expect(w.abhaken(musterKatalog('ff').karte('30-001')!), isNull, reason: 'wer Foil sucht, will Foil');
  });

  group('Set-Seite', () {
    setUpAll(echteSchriftLaden);
    setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
    tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

    late Map<String, int> gewuenscht;

    Future<void> aufbauen(WidgetTester tester, Spiel spiel, SetFortschritt s) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      gewuenscht = {};
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: SetDetailView(
          spiel: spiel,
          fortschritt: s,
          priceOf: (k) => musterPreise[spiel.id]?[k.id] ?? 0,
          wunschliste: Wunschliste(),
          aufWunschliste: (m) => gewuenscht = m,
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    testWidgets('umschalten, nach Teilen filtern, Auswahl auf die Wunschliste', (tester) async {
      await aufbauen(tester, Spiel.magic, set('mtg', 'NEO', {}));
      expect(find.text('0 von 2 Grundkarten'), findsOneWidget);
      expect(find.text('Alle 2 fehlenden auf die Wunschliste'), findsOneWidget);

      await tippe(tester, find.text('Master-Set'));
      expect(find.text('0 von 4 Karten'), findsOneWidget);
      expect(find.text('132,60 €'), findsOneWidget, reason: '0,10 + 30 + 42,50 + 60');
      await tippe(tester, find.text('Alle 4 fehlenden auf die Wunschliste'));
      expect(gewuenscht, {'NEO-302': 1, 'NEO-266': 1, 'NEO-266-FOIL': 1, 'NEO-412': 1});

      await tippe(tester, find.text('Foil · 1'));
      expect(find.text('42,50 €'), findsWidgets);
      await tippe(tester, find.text('Fehlende Karte auf die Wunschliste'));
      expect(gewuenscht, {'NEO-266-FOIL': 1});

      await tippe(tester, find.text('Normales Set'));
      expect(find.text('Foil · 1'), findsNothing);
      expect(find.text('0 von 2 Grundkarten'), findsOneWidget);
    });

    testWidgets('komplett ist komplett - auch wenn das Master-Set noch offen ist', (tester) async {
      await aufbauen(tester, Spiel.magic, set('mtg', 'NEO', {'NEO-266', 'NEO-302'}));
      expect(find.text('Alle Grundkarten dieses Sets sind in deiner Sammlung.'), findsOneWidget);
      expect(find.text('100 %'), findsOneWidget);
      await tippe(tester, find.text('Master-Set'));
      expect(find.text('50 %'), findsOneWidget);
      expect(find.text('Alle 2 fehlenden auf die Wunschliste'), findsOneWidget);
    });

    testWidgets('gibt es nur Grundkarten, fehlt der Umschalter', (tester) async {
      await aufbauen(tester, Spiel.magic, set('mtg', 'LEA', {'LEA-161'}));
      expect(find.text('Master-Set'), findsNothing);
      expect(find.text('1 von 3 Grundkarten'), findsOneWidget);
    });
  });
}
