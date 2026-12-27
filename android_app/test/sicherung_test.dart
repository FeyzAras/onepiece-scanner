import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/sicherung.dart';
import 'package:onepiece_scanner/sicherung_view.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/zielpreis.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ein Ordner im Arbeitsspeicher.
class _Ordner extends SicherungsOrdner {
  final Map<String, Uint8List> dateien = {};
  final List<String> geloest = [];
  ({String ordner, String name})? wahl = (ordner: 'baum:tcg', name: 'Documents/TCG');
  bool weg = false;
  String? schreibfehler;

  /// Haelt das Schreiben an, bis er erfuellt ist.
  Completer<void>? bremse;
  int gleichzeitig = 0, hoechstens = 0;

  @override
  Future<({String ordner, String name})?> waehlen() async => wahl;

  @override
  Future<void> loesen(String ordner) async => geloest.add(ordner);

  void _pruefen() {
    if (weg) throw const OrdnerFehlt();
  }

  @override
  Future<List<({String datei, String name, int? groesse})>> liste(String ordner) async {
    _pruefen();
    return [for (final e in dateien.entries) (datei: 'datei:${e.key}', name: e.key, groesse: e.value.length)];
  }

  @override
  Future<String> schreiben(String ordner, String name, Uint8List bytes) async {
    _pruefen();
    if (schreibfehler != null) throw PlatformException(code: 'DATEI', message: schreibfehler);
    gleichzeitig++;
    if (gleichzeitig > hoechstens) hoechstens = gleichzeitig;
    await bremse?.future;
    gleichzeitig--;
    dateien[name] = bytes;
    return 'datei:$name';
  }

  @override
  Future<Uint8List> lesen(String datei) async => dateien[datei.substring(6)]!;

  @override
  Future<void> loeschen(String datei) async => dateien.remove(datei.substring(6));
}

void main() {
  late _Ordner ordner;
  late DateTime uhr;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ordner = _Ordner();
    uhr = DateTime(2026, 12, 27, 18, 30, 5);
  });

  AutoSicherung neue() => AutoSicherung(zugriff: ordner, jetzt: () => uhr);

  CollectionState sammlung(int karten, {Map<String, Zielpreis> ziele = const {}}) => CollectionState(
        folders: const [ScanFolder(id: 'default', name: 'Meine Sammlung')],
        activeFolderId: 'default',
        scans: [
          for (var i = 0; i < karten; i++)
            StoredScan(cardId: 'OP01-00$i', folderId: 'default', how: 'number', at: DateTime(2026, 12, 1 + i)),
        ],
        ziele: ziele,
      );

  Future<void> speichern(int karten, {Spiel spiel = Spiel.onePiece}) =>
      CollectionStore.save(sammlung(karten), spiel: spiel);

  group('Dateinamen', () {
    test('hin und zurueck, fuer jedes Spiel', () {
      for (final s in Spiel.alle) {
        final d = Sicherungsdatei.aus('x', Sicherungsdatei.dateiname(s, uhr))!;
        expect((d.spiel, d.am), (s, uhr));
      }
      expect(Sicherungsdatei.dateiname(Spiel.onePiece, uhr), 'onepiece-autosicherung-2026-12-27_18-30-05.json');
    });

    test('fremde Dateien und Exporte von Hand werden nie als eigene erkannt', () {
      for (final name in [
        'onepiece-sammlung-sicherung-2026-12-27.json',
        'onepiece-autosicherung-2026-12-27_18-30-05 (1).json',
        'schach-autosicherung-2026-12-27_18-30-05.json',
        'onepiece-autosicherung-2026-12-27_18-30-05.json.tmp',
        'Urlaub.jpg',
      ]) {
        expect(Sicherungsdatei.aus('x', name), isNull, reason: name);
      }
    });
  });

  group('Aufheben', () {
    Sicherungsdatei datei(DateTime am, [Spiel spiel = Spiel.onePiece]) =>
        Sicherungsdatei(datei: '$am', name: Sicherungsdatei.dateiname(spiel, am), spiel: spiel, am: am);

    test('je Tag die neueste, sieben Tage lang; davor eine je Monat', () {
      final alle = [
        // Drei Sicherungen je Tag, vom 1. November bis 27. Dezember
        for (var tag = DateTime(2026, 11, 1); tag.isBefore(DateTime(2026, 12, 28)); tag = DateTime(tag.year, tag.month, tag.day + 1))
          for (final stunde in [8, 12, 20]) datei(DateTime(tag.year, tag.month, tag.day, stunde)),
      ];
      final weg = Sicherungsdatei.ueberzaehlige(alle).toSet();
      final bleibt = alle.where((d) => !weg.contains(d)).map((d) => d.am).toList();
      expect(bleibt, [DateTime(2026, 11, 30, 20), for (var t = 21; t <= 27; t++) DateTime(2026, 12, t, 20)]);
    });

    test('hoechstens zwoelf Monate; lange Pausen kosten nichts', () {
      final monatlich = [for (var m = 1; m <= 15; m++) datei(DateTime(2025, m, 5))];
      final weg = Sicherungsdatei.ueberzaehlige(monatlich);
      expect(weg.map((d) => d.am), [DateTime(2025, 3, 5), DateTime(2025, 2, 5), DateTime(2025, 1, 5)]);
    });

    test('jedes Spiel zaehlt fuer sich', () {
      expect(Sicherungsdatei.ueberzaehlige([datei(uhr), datei(uhr, Spiel.onePiece == Spiel.alle.first ? Spiel.alle[1] : Spiel.alle.first)]), isEmpty);
    });
  });

  group('Sichern', () {
    test('Ordner waehlen sichert sofort jedes Spiel mit Inhalt', () async {
      await speichern(3);
      await speichern(1, spiel: Spiel.alle[1]);
      await speichern(0, spiel: Spiel.alle[2]);
      final s = neue();
      expect(await s.ordnerWaehlen(), isTrue);
      expect(ordner.dateien.keys, unorderedEquals([
        Sicherungsdatei.dateiname(Spiel.onePiece, uhr),
        Sicherungsdatei.dateiname(Spiel.alle[1], uhr),
      ]), reason: 'die leere Sammlung nicht');
      expect((s.an, s.ordnerName, s.zuletzt, s.fehler), (true, 'Documents/TCG', uhr, null));
      final inhalt = jsonDecode(utf8.decode(ordner.dateien.values.first)) as Map;
      expect(inhalt['kind'], 'collection-backup');
      expect((inhalt['state'] as Map)['scans'], hasLength(3));
    });

    test('abgebrochene Auswahl aendert nichts', () async {
      ordner.wahl = null;
      final s = neue();
      expect(await s.ordnerWaehlen(), isFalse);
      expect(s.an, isFalse);
    });

    test('nur bei Aenderungen - auch nach einem Neustart der App', () async {
      await speichern(1);
      final s = neue();
      await s.ordnerWaehlen();
      uhr = uhr.add(const Duration(hours: 1));
      expect(await s.sichern(), 0);
      expect(s.zuletzt, uhr.subtract(const Duration(hours: 1)));

      final nachNeustart = neue();
      await nachNeustart.laden();
      expect(nachNeustart.an, isTrue);
      expect(await nachNeustart.sichern(pruefen: true), 0);
      await speichern(2);
      expect(await nachNeustart.sichern(), 1);
      expect(nachNeustart.zuletzt, uhr);
      expect(await nachNeustart.sichern(alle: true), 1, reason: '"Jetzt sichern" schreibt immer');
    });

    test('raeumt nur eigene alte Dateien auf', () async {
      final fremd = Sicherungsdatei.dateiname(Spiel.onePiece, DateTime(2026, 12, 1));
      ordner.dateien[fremd] = Uint8List(1);
      ordner.dateien['Urlaub.jpg'] = Uint8List(1);
      await speichern(1);
      final s = neue();
      await s.ordnerWaehlen();
      final erste = Sicherungsdatei.dateiname(Spiel.onePiece, uhr);
      uhr = uhr.add(const Duration(minutes: 5));
      await speichern(2);
      await s.sichern();
      expect(ordner.dateien.keys, unorderedEquals([fremd, 'Urlaub.jpg', Sicherungsdatei.dateiname(Spiel.onePiece, uhr)]),
          reason: '$erste ist durch die neuere von heute ersetzt');
    });

    test('leere und unlesbare Staende verdraengen keine gute Sicherung', () async {
      await speichern(2);
      final s = neue();
      await s.ordnerWaehlen();
      await speichern(0);
      expect(await s.sichern(), 0);
      SharedPreferences.setMockInitialValues({
        'autosicherung': (await SharedPreferences.getInstance()).getString('autosicherung')!,
        'collection_v2': '{kaputt',
      });
      final t = neue();
      await t.laden();
      expect(await t.sichern(alle: true), 0);
      expect(t.fehler, isNull);
      expect(ordner.dateien, hasLength(1));
    });

    test('Ordner weg: Hinweis, und nach der Rueckkehr geht es weiter', () async {
      await speichern(1);
      final s = neue();
      await s.ordnerWaehlen();
      ordner.weg = true;
      expect(await s.sichern(pruefen: true), 0);
      expect(s.fehler, contains('nicht mehr erreichbar'));
      final nachNeustart = neue();
      await nachNeustart.laden();
      expect(nachNeustart.fehler, isNotNull, reason: 'die Startseite zeigt es weiter an');
      ordner.weg = false;
      await nachNeustart.sichern();
      expect(nachNeustart.fehler, isNull);
    });

    test('Schreibfehler: spaeter wird nachgeholt', () async {
      await speichern(1);
      ordner.schreibfehler = 'kein Platz';
      final s = neue();
      await s.ordnerWaehlen();
      expect(s.fehler, contains('kein Platz'));
      expect(s.zuletzt, isNull);
      ordner.schreibfehler = null;
      expect(await s.sichern(), 1);
      expect(s.fehler, isNull);
    });

    test('im Ordner geloeschte Dateien werden beim naechsten Start neu geschrieben', () async {
      await speichern(1);
      final s = neue();
      await s.ordnerWaehlen();
      ordner.dateien.clear();
      expect(await s.sichern(), 0);
      expect(await s.sichern(pruefen: true), 1);
    });

    test('nie zwei Laeufe gleichzeitig', () async {
      await speichern(1);
      final s = neue();
      await s.ordnerWaehlen();
      await speichern(2);
      uhr = uhr.add(const Duration(seconds: 1));
      ordner.bremse = Completer();
      final erster = s.sichern(), zweiter = s.sichern();
      await pumpEventQueue();
      ordner.bremse!.complete();
      expect(await Future.wait([erster, zweiter]), [1, 0]);
      expect(ordner.hoechstens, 1);
    });

    test('anderer Ordner: altes Recht zurueckgeben, alles neu schreiben; ausschalten laesst die Dateien', () async {
      await speichern(1);
      final s = neue();
      await s.ordnerWaehlen();
      ordner.dateien.clear();
      ordner.wahl = (ordner: 'baum:sd', name: 'SD-Karte');
      await s.ordnerWaehlen();
      expect(ordner.geloest, ['baum:tcg']);
      expect(ordner.dateien, hasLength(1));
      await s.ausschalten();
      expect(ordner.geloest, ['baum:tcg', 'baum:sd']);
      expect(ordner.dateien, hasLength(1));
      expect(await s.sichern(alle: true), 0);
      final t = neue();
      await t.laden();
      expect(t.an, isFalse);
    });
  });

  test('Zurueckholen: Inhalt pruefen, falsches Spiel und kaputte Datei ablehnen', () async {
    await CollectionStore.save(sammlung(2, ziele: const {'OP01-016': Zielpreis(unterCent: 400)}));
    final s = neue();
    await s.ordnerWaehlen();
    final d = (await s.dateien()).single;
    final inhalt = (await s.oeffnen(d))!;
    expect(inhalt.stand.scans, hasLength(2));
    expect(inhalt.stand.ziele, hasLength(1));

    final roh = ordner.dateien[d.name]!;
    ordner.dateien[d.name] = Uint8List.sublistView(roh, 0, roh.length ~/ 2);
    expect(await s.oeffnen(d), isNull, reason: 'halbe Datei');
    ordner.dateien[d.name] = utf8.encode('{"state":{"spiel":"mtg","scans":[{"id":"x"}]}}');
    expect(await s.oeffnen(d), isNull, reason: 'Inhalt von Magic unter dem Namen von One Piece');
    ordner.dateien[d.name] = utf8.encode('{"state":{"scans":[]}}');
    expect(await s.oeffnen(d), isNull, reason: 'leer');
  });

  test('zeitText', () {
    final jetzt = DateTime(2026, 3, 30, 0, 10);
    expect(zeitText(DateTime(2026, 3, 30, 0, 5), jetzt: jetzt), 'heute, 00:05');
    expect(zeitText(DateTime(2026, 3, 29, 1, 30), jetzt: jetzt), 'gestern, 01:30', reason: 'Tag der Zeitumstellung');
    expect(zeitText(DateTime(2026, 3, 28, 23), jetzt: jetzt), '28.03.2026, 23:00');
  });

  group('Seite', () {
    late AutoSicherung s;
    late List<Spiel> zurueck;

    Future<void> aufbauen(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      zurueck = [];
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: SicherungSeite(sicherung: s, onZurueckgeholt: (spiel) async => zurueck.add(spiel)),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('einschalten, jetzt sichern, ausschalten', (tester) async {
      await speichern(2);
      s = neue();
      await aufbauen(tester);
      await tester.tap(find.text('Ordner auswählen'));
      await tester.pumpAndSettle();
      expect(find.text('Ordner: Documents/TCG'), findsOneWidget);
      expect(find.textContaining('Zuletzt gesichert'), findsOneWidget);
      expect(find.text('Zurückholen'), findsOneWidget);

      uhr = uhr.add(const Duration(days: 1));
      await tester.tap(find.text('Jetzt sichern'));
      await tester.pumpAndSettle();
      expect(find.text('Gesichert: 1 Datei.'), findsOneWidget);
      // Die Meldung am unteren Rand verdeckt sonst das Ende der Liste
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('1 ältere anzeigen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 ältere anzeigen'));
      await tester.pumpAndSettle();
      expect(find.text('Zurückholen', skipOffstage: false), findsNWidgets(2));

      await tester.ensureVisible(find.text('Ausschalten', skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ausschalten'));
      await tester.pumpAndSettle();
      expect(find.text('Ordner auswählen'), findsOneWidget);
      expect(ordner.dateien, hasLength(2));
    });

    testWidgets('zurueckholen fragt nach, ersetzt und sagt Bescheid', (tester) async {
      await speichern(3);
      s = neue();
      await s.ordnerWaehlen();
      await speichern(1);
      await aufbauen(tester);
      await tester.tap(find.text('Zurückholen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 Karten'), findsOneWidget);
      expect(find.textContaining('mit 1 Karte.'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect((await CollectionStore.load()).scans, hasLength(1));
      expect(zurueck, isEmpty);

      await tester.tap(find.text('Zurückholen'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Zurückholen'));
      await tester.pumpAndSettle();
      expect((await CollectionStore.load()).scans, hasLength(3));
      expect(zurueck, [Spiel.onePiece]);
      expect(await CollectionStore.backupTime(), isNotNull, reason: 'der alte Stand bleibt für „Rückgängig"');
    });

    testWidgets('Fehler steht rot auf der Kachel der Startseite', (tester) async {
      await speichern(1);
      s = neue();
      Future<void> kachel() => tester.pumpWidget(MaterialApp(
            home: Scaffold(body: SicherungsKachel(sicherung: s, onTap: () {})),
          ));
      await kachel();
      expect(find.textContaining('Aus.'), findsOneWidget);
      await s.ordnerWaehlen();
      await tester.pump();
      expect(find.textContaining('An · zuletzt'), findsOneWidget);
      ordner.weg = true;
      await s.sichern(pruefen: true);
      await tester.pump();
      expect(find.textContaining('nicht mehr erreichbar'), findsOneWidget);
    });
  });
}
