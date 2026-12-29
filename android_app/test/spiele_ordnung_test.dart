import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/home_page.dart';
import 'package:onepiece_scanner/main.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiele_ordnung.dart';
import 'package:onepiece_scanner/spiele_ordnung_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hilfe/schrift.dart';

/// Reihenfolge und Ausblenden der Kartenspiele: die Regeln, die Seite dazu und die Startseite.
void main() {
  const schluessel = 'spiele_ordnung_v1';
  List<String> ids(Iterable<Spiel> l) => [for (final s in l) s.id];

  group('Regeln', () {
    test('ohne eigene Wahl: alle Spiele, uebliche Reihenfolge', () async {
      SharedPreferences.setMockInitialValues({});
      final o = await SpieleOrdnung.laden();
      expect(o.sichtbar, Spiel.alle);
      expect(o.anzahlAusgeblendet, 0);
      expect(o.einziges, isNull);
    });

    test('Reihenfolge und Ausblenden ueberstehen den Neustart', () async {
      SharedPreferences.setMockInitialValues({});
      await SpieleOrdnung.standard
          .verschoben(2, 0)
          .mitSichtbarkeit(Spiel.finalFantasy, false)
          .mitSichtbarkeit(Spiel.magic, false)
          .speichern();
      final o = await SpieleOrdnung.laden();
      expect(ids(o.spiele), ['pkm', 'op', 'mtg', 'lor', 'fw', 'ff']);
      expect(ids(o.sichtbar), ['pkm', 'op', 'lor', 'fw']);
      expect(o.anzahlAusgeblendet, 2);
      // Wieder eingeblendet steht es an seinem alten Platz
      expect(ids(o.mitSichtbarkeit(Spiel.magic, true).sichtbar), ['pkm', 'op', 'mtg', 'lor', 'fw']);
    });

    test('das letzte sichtbare Spiel bleibt', () {
      var o = SpieleOrdnung.standard;
      for (final s in Spiel.alle) {
        o = o.mitSichtbarkeit(s, false);
      }
      expect(o.einziges, Spiel.alle.last);
      expect(ids(o.sichtbar), [Spiel.alle.last.id]);
    });

    test('unbekannte, doppelte und fehlende Kennungen schaden nicht', () {
      final o = SpieleOrdnung.aus(['xyz', 'lor', 'lor', 'op'], ['abc', 'op']);
      expect(ids(o.spiele), ['lor', 'op', 'mtg', 'pkm', 'fw', 'ff'], reason: 'neue Spiele stehen eingeblendet am Ende');
      expect(ids(o.sichtbar), ['lor', 'mtg', 'pkm', 'fw', 'ff']);
      expect(SpieleOrdnung.aus([], ids(Spiel.alle)).sichtbar, Spiel.alle, reason: 'nie eine leere Startseite');
    });

    test('unlesbar gespeichert: alle Spiele', () async {
      for (final roh in ['kaputt', '[]', '{"reihenfolge":3}', '{}']) {
        SharedPreferences.setMockInitialValues({schluessel: roh});
        expect((await SpieleOrdnung.laden()).sichtbar, Spiel.alle, reason: roh);
      }
    });
  });

  group('Oberflaeche', () {
    setUpAll(echteSchriftLaden);
    setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
    tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

    const alarmKanal = MethodChannel('de.feyzaras.onepiece_scanner/preisalarm');

    Future<void> weiter(WidgetTester tester, [int mal = 12]) async {
      for (var i = 0; i < mal; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await weiter(tester);
    }

    /// Startet die App. [ziel]: Sie wurde ueber eine Preis-Mitteilung geoeffnet.
    Future<void> starten(WidgetTester tester, {double schrift = 1, String? ziel}) async {
      final boten = tester.binding.defaultBinaryMessenger;
      boten.setMockMethodCallHandler(const MethodChannel('google_mlkit_text_recognizer'), (_) async => null);
      boten.setMockMethodCallHandler(alarmKanal, (ruf) async => ruf.method == 'startZiel' ? ziel : null);
      addTearDown(() => boten.setMockMethodCallHandler(alarmKanal, null));
      rootBundle.clear();
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = schrift;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(const TcgScannerApp());
      await weiter(tester);
    }

    Future<void> abbauen(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    }

    /// Die Spiele der Startseite von oben nach unten.
    List<String> kacheln(WidgetTester tester) {
      final l = [
        for (final s in Spiel.alle)
          if (find.byKey(ValueKey('spiel-${s.id}')) case final f when f.evaluate().isNotEmpty) (s.id, tester.getTopLeft(f).dy),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      return [for (final (id, _) in l) id];
    }

    Future<void> ziehen(WidgetTester tester, String name, double dy) async {
      final griff = find.descendant(of: find.byTooltip('$name verschieben'), matching: find.byIcon(Icons.drag_handle));
      final finger = await tester.startGesture(tester.getCenter(griff));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(Offset(0, dy / 10));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await finger.up();
      await weiter(tester);
    }

    testWidgets('anpassen: ziehen, ausblenden, Neustart, wieder einblenden', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await starten(tester);
      expect(kacheln(tester).first, 'op');
      expect(find.textContaining('ausgeblendet'), findsNothing);

      await tippe(tester, find.text('Anpassen'));
      expect(find.byType(SpieleOrdnungSeite), findsOneWidget);
      await ziehen(tester, 'Lorcana', -400);
      for (final id in ['mtg', 'fw', 'ff']) {
        await tippe(tester, find.byKey(ValueKey('zeigen-$id')));
      }
      expect(find.text('ausgeblendet'), findsNWidgets(3));
      await tester.binding.handlePopRoute();
      await weiter(tester);
      expect(kacheln(tester), ['lor', 'op', 'pkm']);
      expect(find.text('3 Spiele ausgeblendet'), findsOneWidget);
      await abbauen(tester);

      await starten(tester);
      expect(kacheln(tester), ['lor', 'op', 'pkm'], reason: 'nach dem Neustart unveraendert');
      expect(find.byType(HomePage), findsNothing, reason: 'bei mehreren Spielen entscheidet der Nutzer');
      await tippe(tester, find.text('3 Spiele ausgeblendet'));
      await tippe(tester, find.byKey(const ValueKey('zeigen-mtg')));
      await tester.binding.handlePopRoute();
      await weiter(tester);
      expect(kacheln(tester), ['lor', 'op', 'mtg', 'pkm']);
      expect(find.text('2 Spiele ausgeblendet'), findsOneWidget);
      await abbauen(tester);
    });

    testWidgets('das letzte sichtbare Spiel laesst sich nicht ausblenden', (tester) async {
      SharedPreferences.setMockInitialValues({});
      SpieleOrdnung? zuletzt;
      await tester.pumpWidget(MaterialApp(
        home: SpieleOrdnungSeite(
          ordnung: SpieleOrdnung.aus([], ['mtg', 'pkm', 'lor', 'fw']),
          karten: const {'op': 12, 'mtg': 1},
          onAendern: (o) => zuletzt = o,
        ),
      ));
      expect(find.text('ausgeblendet · 1 Karte'), findsOneWidget, reason: 'man sieht, was dahinter liegt');
      await tippe(tester, find.byKey(const ValueKey('zeigen-ff')));
      expect(zuletzt!.einziges, Spiel.onePiece);
      expect(find.text('12 Karten · ein Spiel bleibt immer sichtbar'), findsOneWidget);
      expect(find.textContaining('One Piece öffnet sich beim Start jetzt direkt'), findsOneWidget);
      expect(tester.widget<Switch>(find.byKey(const ValueKey('zeigen-op'))).onChanged, isNull);
    });

    testWidgets('nur ein Spiel: oeffnet sich beim Start, danach nicht noch einmal', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await SpieleOrdnung.aus([], ['mtg', 'pkm', 'lor', 'fw', 'ff']).speichern();
      await starten(tester);
      expect(tester.widget<HomePage>(find.byType(HomePage)).spiel, Spiel.onePiece);

      await tippe(tester, find.text('Spiel wechseln'));
      await weiter(tester, 20);
      expect(find.byType(HomePage), findsNothing);
      expect(kacheln(tester), ['op']);
      expect(find.text('5 Spiele ausgeblendet'), findsOneWidget);
      await abbauen(tester);
    });

    testWidgets('eine angetippte Mitteilung geht vor, auch bei einem ausgeblendeten Spiel', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await SpieleOrdnung.aus([], ['op', 'pkm', 'lor', 'fw', 'ff']).speichern();
      await starten(tester, ziel: 'preisaenderungen');
      final seite = tester.widget<HomePage>(find.byType(HomePage));
      expect((seite.spiel, seite.preiseZeigen), (Spiel.onePiece, true));
      await abbauen(tester);

      // Ein Ziel, das diese Fassung nicht kennt, haelt den Start nicht auf
      SharedPreferences.setMockInitialValues({});
      await SpieleOrdnung.aus([], ['mtg', 'pkm', 'lor', 'fw', 'ff']).speichern();
      await starten(tester, ziel: 'preisaenderungen:neu');
      expect(tester.widget<HomePage>(find.byType(HomePage)).preiseZeigen, isFalse);
      await abbauen(tester);
    });

    testWidgets('grosse Schrift auf 360 dp: Startseite und Anpassen passen', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await SpieleOrdnung.aus(['ff'], ['op']).speichern();
      await starten(tester, schrift: 1.4);
      expect(tester.takeException(), isNull, reason: 'Startseite');
      await tippe(tester, find.text('Anpassen'));
      expect(tester.takeException(), isNull, reason: 'Anpassen');
      await tester.dragUntilVisible(
          find.textContaining('Ausblenden löscht nichts'), find.byType(Scrollable).last, const Offset(0, -80));
      expect(tester.takeException(), isNull);
      await abbauen(tester);
    });
  });
}
