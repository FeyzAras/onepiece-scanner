import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/wishlist.dart';
import 'package:onepiece_scanner/wishlist_view.dart';
import 'package:onepiece_scanner/zielpreis.dart';
import 'package:onepiece_scanner/zielpreis_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Zielpreis einer Karte: Modell, Speicherung und das Blatt zum Setzen. Was daraus eine
/// Mitteilung macht, steht in PreisAlarmLogikTest.kt.
void main() {
  const nami =
      OpCard(id: 'OP01-016', baseId: 'OP01-016', alt: false, name: 'Nami', rarity: 'R', cardType: 'CHARACTER', effect: '');

  group('Modell', () {
    test('Text und "erreicht" fuer beide Richtungen', () {
      const unter = Zielpreis(unterCent: 400), ueber = Zielpreis(ueberCent: 1000);
      const beide = Zielpreis(unterCent: 400, ueberCent: 1000);
      expect(unter.text, 'höchstens 4,00 €');
      expect(ueber.text, 'mindestens 10,00 €');
      expect(beide.text, 'höchstens 4,00 € oder mindestens 10,00 €');
      expect([3.99, 4.0, 4.01].map(unter.erreicht), [true, true, false]);
      expect([9.99, 10.0].map(ueber.erreicht), [false, true]);
      expect(beide.erreicht(5), isFalse);
      expect(unter.erreicht(0), isFalse, reason: '0 heißt: kein Preis');
    });

    test('JSON hin und zurueck, Unbrauchbares wird zu null', () {
      const z = Zielpreis(unterCent: 400, abCent: 450);
      expect(z.toJson(), {'u': 400, 'ab': 450});
      expect(Zielpreis.fromJson(z.toJson()), z);
      for (final kaputt in [null, 'x', <String, Object>{}, {'ab': 5}, {'u': 0}, {'o': -3}, {'u': 'vier'}]) {
        expect(Zielpreis.fromJson(kaputt), isNull, reason: '$kaputt');
      }
    });

    test('Setzen speichert, Laden nicht; gleiche Werte loesen nichts aus', () {
      var gespeichert = 0;
      final ziele = Zielpreise(onAenderung: () => gespeichert++);
      ziele.laden(const {'OP01-016': Zielpreis(unterCent: 400)});
      expect(gespeichert, 0);
      ziele.setzen('OP01-016', const Zielpreis(unterCent: 400));
      ziele.setzen('OP99-999', null);
      expect(gespeichert, 0);
      ziele.setzen('OP01-016', const Zielpreis(unterCent: 300));
      expect(gespeichert, 1);
      ziele.setzen('OP01-016', null);
      expect(gespeichert, 2);
      expect(ziele.leer, isTrue);
    });

    test('andere Cardmarket-Version: neuer Bezugspreis, das Ziel bleibt', () {
      final ziele = Zielpreise()..setzen('OP17-040', const Zielpreis(ueberCent: 5000, abCent: 20));
      ziele.neuerBezug('OP17-040', 74.46);
      expect(ziele.von('OP17-040'), const Zielpreis(ueberCent: 5000, abCent: 7446));
      ziele.neuerBezug('OP99-999', 1);
      expect(ziele.von('OP99-999'), isNull);
    });
  });

  group('Speicherung', () {
    const ziel = Zielpreis(unterCent: 400, ueberCent: 900, abCent: 450);
    const nurZiel = CollectionState(
        folders: [ScanFolder(id: 'default', name: 'Meine Sammlung')], activeFolderId: 'default', scans: [], ziele: {'OP01-016': ziel});

    test('steckt im Datensatz der Sammlung; kaputte Eintraege fallen einzeln weg', () {
      expect(CollectionStore.parse(CollectionStore.encode(nurZiel))!.ziele, {'OP01-016': ziel});
      final gemischt = CollectionStore.parse('{"scans":[],"ziele":{"A":{"u":100},"B":{"ab":3},"C":7}}')!;
      expect(gemischt.ziele.keys, ['A']);
      expect(CollectionStore.parse('{"scans":[],"ziele":[1]}')!.ziele, isEmpty);
    });

    test('ohne Zielpreise bleibt der Datensatz wie vorher', () {
      const ohne = CollectionState(folders: [], activeFolderId: 'default', scans: []);
      expect(CollectionStore.encode(ohne), isNot(contains('ziele')));
      expect(ohne.hatInhalt, isFalse);
    });

    test('eine Sicherung ohne Karten, aber mit Zielpreis laesst sich einspielen', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await CollectionStore.importRaw('{"scans":[]}'), isFalse, reason: 'leer bleibt verboten');
      expect(await CollectionStore.importRaw(CollectionStore.encode(nurZiel)), isTrue);
      expect((await CollectionStore.load()).ziele, {'OP01-016': ziel});
    });
  });

  group('Blatt', () {
    late Zielpreise ziele;
    late bool erlaubt;
    late List<String> aufrufe;

    setUp(() {
      ziele = Zielpreise();
      erlaubt = true;
      aufrufe = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('de.feyzaras.onepiece_scanner/preisalarm'),
        (call) async {
          aufrufe.add(call.method);
          return call.method == 'erlaubt' || call.method == 'anfragen' ? erlaubt : null;
        },
      );
    });

    Future<void> aufbauen(WidgetTester tester, {double preis = 4.50}) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(body: ZielpreisZeile(zielpreise: ziele, karte: nami, preis: preis)),
      ));
      await tester.tap(find.byType(ZielpreisZeile));
      await tester.pumpAndSettle();
    }

    final speichern = find.widgetWithText(FilledButton, 'Speichern');
    bool aktiv(WidgetTester tester) => tester.widget<FilledButton>(speichern).onPressed != null;

    testWidgets('Betrag eintippen und speichern', (tester) async {
      await aufbauen(tester);
      expect(find.text('heute 4,50 €'), findsOneWidget);
      expect(aktiv(tester), isFalse, reason: 'noch nichts eingetragen');
      await tester.enterText(find.byType(TextField).first, '4');
      await tester.pump();
      await tester.tap(speichern);
      await tester.pumpAndSettle();
      expect(ziele.von('OP01-016'), const Zielpreis(unterCent: 400, abCent: 450));
      expect(find.text('Zielpreis: höchstens 4,00 €'), findsOneWidget);
      expect(aufrufe, ['erlaubt'], reason: 'wer schon darf, wird nicht noch einmal gefragt');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('Vorschlag in Prozent fuellt das Feld', (tester) async {
      await aufbauen(tester);
      await tester.tap(find.text('+100 %'));
      await tester.pump();
      expect(find.text('9,00'), findsOneWidget);
      await tester.tap(speichern);
      await tester.pumpAndSettle();
      expect(ziele.von('OP01-016'), const Zielpreis(ueberCent: 900, abCent: 450));
    });

    testWidgets('Unsinn wird erklaert statt gespeichert', (tester) async {
      await aufbauen(tester);
      await tester.enterText(find.byType(TextField).first, 'abc');
      await tester.pump();
      expect(find.textContaining('Betrag wie 4,50'), findsOneWidget);
      expect(aktiv(tester), isFalse);
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.enterText(find.byType(TextField).last, '5');
      await tester.pump();
      expect(find.textContaining('muss kleiner sein'), findsOneWidget);
      expect(aktiv(tester), isFalse);
    });

    testWidgets('heute schon erreicht: Hinweis, speichern geht trotzdem', (tester) async {
      await aufbauen(tester, preis: 3.80);
      await tester.enterText(find.byType(TextField).first, '4,00');
      await tester.pump();
      expect(find.textContaining('heute schon erreicht'), findsOneWidget);
      await tester.tap(speichern);
      await tester.pumpAndSettle();
      expect(find.text('Heute erreicht.'), findsOneWidget);
    });

    testWidgets('Mitteilungen abgelehnt: gespeichert, mit Hinweis und Weg zu den Einstellungen', (tester) async {
      erlaubt = false;
      await aufbauen(tester);
      await tester.enterText(find.byType(TextField).first, '4');
      await tester.pump();
      await tester.tap(speichern);
      await tester.pumpAndSettle();
      expect(ziele.leer, isFalse);
      expect(aufrufe, ['erlaubt', 'anfragen']);
      expect(find.textContaining('Mitteilungen sind für die App blockiert'), findsOneWidget);
      await tester.tap(find.text('Erlauben'));
      await tester.pump();
      expect(aufrufe.last, 'einstellungen');
    });

    testWidgets('aendern und entfernen', (tester) async {
      ziele.laden(const {'OP01-016': Zielpreis(unterCent: 400, abCent: 500)});
      await aufbauen(tester);
      expect(find.text('4,00'), findsOneWidget, reason: 'das bisherige Ziel steht im Feld');
      await tester.tap(find.text('Entfernen'));
      await tester.pumpAndSettle();
      expect(ziele.leer, isTrue);
      expect(find.text('Zielpreis setzen'), findsOneWidget);
    });

    testWidgets('Karte ohne Preis: keine Prozente, das Ziel hat keinen Bezugspreis', (tester) async {
      await aufbauen(tester, preis: 0);
      expect(find.text('heute kein Preis'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '4');
      await tester.pump();
      await tester.tap(speichern);
      await tester.pumpAndSettle();
      expect(ziele.von('OP01-016'), const Zielpreis(unterCent: 400));
    });
  });

  testWidgets('Wunschliste: Zielpreis steht an der Karte und laesst sich dort setzen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final wunsch = Wunschliste()..laden(const {'OP01-016': 1, 'WEG-001': 1});
    final ziele = Zielpreise();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: WunschlisteSeite(
        wunschliste: wunsch,
        zielpreise: ziele,
        karteVon: (id) => id == nami.id ? nami : null,
        preisVon: (_) => 4.50,
      ),
    ));
    expect(find.text('Zielpreis setzen'), findsOneWidget, reason: 'nicht bei der unbekannten Karte');
    ziele.setzen('OP01-016', const Zielpreis(unterCent: 400));
    await tester.pump();
    expect(find.text('Ziel: höchstens 4,00 €'), findsOneWidget);
    ziele.setzen('OP01-016', const Zielpreis(unterCent: 450));
    await tester.pump();
    await tester.tap(find.text('erreicht: höchstens 4,50 €'));
    await tester.pumpAndSettle();
    expect(find.byType(ZielpreisBlatt), findsOneWidget);
  });
}
