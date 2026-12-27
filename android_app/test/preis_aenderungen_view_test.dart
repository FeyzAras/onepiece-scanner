import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/preis_aenderungen_view.dart';
import 'package:onepiece_scanner/preis_alarm.dart';
import 'package:onepiece_scanner/price_history.dart';
import 'package:onepiece_scanner/karten_details.dart';
import 'package:onepiece_scanner/zielpreis.dart';

/// Verlaeufe ohne Netz und ohne Dateien.
class _FesterVerlauf extends HistoryStore {
  final Map<String, SetHistory> daten;

  _FesterVerlauf(this.daten) : super(ordner: () async => Directory.systemTemp);

  @override
  Future<Map<String, SetHistory>> ladenMehrere(Iterable<String> codes, {bool erzwingen = false}) async => {
        for (final c in codes)
          if (daten[c] != null) c: daten[c]!,
      };
}

/// Meldungen ohne Dateien.
class _FesteDateien extends PreisAlarmDateien {
  List<PreisMeldung> liste;
  String gesehenAm = '';

  _FesteDateien(this.liste) : super(ordner: () async => Directory.systemTemp);

  @override
  Future<List<PreisMeldung>> meldungen() async => liste;

  @override
  Future<void> gesehenSetzen(String datum) async => gesehenAm = datum;

  @override
  Future<void> meldungenLoeschen() async => liste = const [];
}

void main() {
  OpCard karte(String id, String name) =>
      OpCard(id: id, baseId: id, alt: false, name: name, rarity: 'C', cardType: 'CHARACTER', effect: '');

  final zoro = karte('OP01-001', 'Zoro');
  final nami = karte('OP01-002', 'Nami');
  CollectionEntry eintrag(OpCard k) => CollectionEntry(card: k, folderId: 'default', how: 'number', at: DateTime(2026, 12));

  final verlauf = _FesterVerlauf({
    'OP01': const SetHistory(
      dates: ['2026-11-20', '2026-11-24', '2026-12-12', '2026-12-18', '2026-12-19'],
      prices: {
        'OP01-001': [999, 100, 120, 150, 300],
        'OP01-002': [null, 500, 480, 480, 400],
      },
    ),
  });

  late _FesteDateien dateien;
  late List<PreisAlarmEinstellungen> gespeichert;

  Future<void> aufbauen(WidgetTester tester, {Zielpreise? ziele, List<PreisMeldung> meldungen = const []}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    gespeichert = [];
    dateien = _FesteDateien([
      ...meldungen,
      const PreisMeldung(datum: '2026-12-19', seit: '2026-12-18', id: 'OP01-001', name: 'Zoro', vorherCent: 20, jetztCent: 150, anzahl: 2),
    ]);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: PreisAenderungenSeite(
        sammlung: [eintrag(zoro), eintrag(zoro), eintrag(nami)],
        historyStore: verlauf,
        wahlVon: (_) => null,
        versionenVon: (_) => const [],
        alarm: const PreisAlarmEinstellungen(),
        onAlarmAendern: (e) async => gespeichert.add(e),
        dateien: dateien,
        zielpreise: ziele,
        karteVon: (id) => [zoro, nami].where((k) => k.id == id).firstOrNull,
        umgebung: ziele == null
            ? null
            : KartenUmgebung(
                katalog: [zoro, nami],
                motiveVon: (k) => [k],
                preisVon: (k) => k.id == zoro.id ? 3.00 : 4.00,
                versionenVon: (_) => const [],
                besitzVon: (_) => 1,
              ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('zeigt Gewinner und Verlierer der Woche, Summe und Zuletzt gemeldet', (tester) async {
    await aufbauen(tester);
    expect(find.textContaining('1 teurer'), findsOneWidget);
    expect(find.textContaining('1 günstiger'), findsOneWidget);
    expect(find.text('+2,80 €'), findsOneWidget, reason: '2 × 1,80 € − 0,80 €');
    expect(find.text('+1,80 €'), findsOneWidget);
    expect(find.text('gesamt +3,60 €'), findsOneWidget);
    expect(find.text('−0,80 €'), findsOneWidget);
    expect(find.text('1,20 € → 3,00 €'), findsOneWidget);

    // Was der Alarm gemeldet hat, steht oben und gilt danach als gesehen
    expect(find.text('Zuletzt gemeldet'), findsOneWidget);
    expect(find.text('+1,30 €'), findsOneWidget);
    expect(find.text('0,20 € → 1,50 € · 18.12. → 19.12.'), findsOneWidget);
    expect(dateien.gesehenAm, '2026-12-19');
  });

  testWidgets('Zielpreise: erreichte zuerst, dazu die Meldung', (tester) async {
    final ziele = Zielpreise()
      ..laden(const {
        'OP01-002': Zielpreis(unterCent: 100),
        'OP01-001': Zielpreis(ueberCent: 250),
        'WEG-001': Zielpreis(unterCent: 100),
      });
    await aufbauen(tester, ziele: ziele, meldungen: const [
      PreisMeldung(
          datum: '2026-12-20', seit: '', id: 'OP01-001', name: 'Zoro', vorherCent: 240, jetztCent: 300, anzahl: 0,
          ziel: Zielpreis(ueberCent: 250)),
    ]);
    expect(find.text('Zielpreise · 2'), findsOneWidget, reason: 'die unbekannte Karte zählt nicht');
    double oben(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(oben('mindestens 2,50 €'), lessThan(oben('höchstens 1,00 €')));
    expect(find.text('erreicht'), findsOneWidget);
    expect(find.text('Zielpreis mindestens 2,50 € erreicht · 20.12.'), findsOneWidget);

    ziele.laden(const {});
    await tester.pump();
    expect(find.textContaining('„Zielpreis setzen"'), findsOneWidget, reason: 'leer: Hinweis, wo es geht');
  });

  testWidgets('Zielpreise ohne Erlaubnis fuer Mitteilungen: Hinweis, bis sie erteilt ist', (tester) async {
    var erlaubt = false;
    final aufrufe = <String>[];
    const kanal = MethodChannel('de.feyzaras.onepiece_scanner/preisalarm');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(kanal, (call) async {
      aufrufe.add(call.method);
      return switch (call.method) { 'erlaubt' || 'anfragen' => erlaubt, _ => null };
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(kanal, null));
    final hinweis = find.textContaining('noch nicht erlaubt');

    await aufbauen(tester, ziele: Zielpreise());
    expect(hinweis, findsNothing, reason: 'ohne Zielpreis gibt es nichts zu melden');

    await tester.pumpWidget(const SizedBox());
    await aufbauen(tester, ziele: Zielpreise()..laden(const {'OP01-002': Zielpreis(unterCent: 100)}));
    expect(hinweis, findsOneWidget);

    // Android fragt nicht mehr nach: dann direkt in die Einstellungen
    await tester.tap(find.text('Erlauben'));
    await tester.pumpAndSettle();
    expect(aufrufe, containsAllInOrder(['anfragen', 'einstellungen']));
    expect(hinweis, findsOneWidget);

    erlaubt = true;
    aufrufe.clear();
    await tester.tap(find.text('Erlauben'));
    await tester.pumpAndSettle();
    expect(aufrufe, isNot(contains('einstellungen')));
    expect(hinweis, findsNothing);
  });

  testWidgets('30 Tage vergleichen hoechstens ab dem 24.11. - mit Hinweis', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('30 Tage'));
    await tester.pumpAndSettle();
    expect(find.text('1,00 € → 3,00 €'), findsOneWidget, reason: 'nicht der falsche Preis vom 20.11.');
    final hinweis = find.textContaining('höchstens ab 24.11.2026');
    await tester.scrollUntilVisible(hinweis, 200, scrollable: find.byType(Scrollable).first);
    expect(hinweis, findsOneWidget);
  });

  testWidgets('"auffällig" zeigt nur Aenderungen ab der Alarm-Schwelle', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('ab 1,00 €'));
    await tester.pumpAndSettle();
    expect(find.text('+1,80 €'), findsOneWidget);
    expect(find.text('−0,80 €'), findsNothing);
  });

  testWidgets('Preisalarm einschalten mit eigener Schwelle', (tester) async {
    // Android-Seite: Mitteilungen nicht erlaubt, und die Anfrage wird abgelehnt
    final aufrufe = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('de.feyzaras.onepiece_scanner/preisalarm'),
      (call) async {
        aufrufe.add(call.method);
        return call.method == 'erlaubt' || call.method == 'anfragen' ? false : null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('de.feyzaras.onepiece_scanner/preisalarm'), null));
    await aufbauen(tester);
    expect(find.text('Preisalarm aus'), findsOneWidget);
    await tester.tap(find.text('Preisalarm aus'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mitteilung bei starker Preisänderung'));
    await tester.pumpAndSettle();
    // Erst gefragt, ob es erlaubt ist, dann um Erlaubnis gebeten - abgelehnt
    expect(aufrufe, containsAllInOrder(['erlaubt', 'anfragen']));
    expect(find.textContaining('blockiert'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(PreisAlarmBlatt), matching: find.text('2,00 €')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Speichern'));
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(gespeichert.single.an, isTrue);
    expect(gespeichert.single.schwelle, 2.0);
    expect(find.text('Preisalarm an · ab 2,00 € je Karte'), findsOneWidget);
  });
}
