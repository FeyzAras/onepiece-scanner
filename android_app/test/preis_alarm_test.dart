import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/preis_alarm.dart';
import 'package:onepiece_scanner/zielpreis.dart';

/// Die Dateien zwischen App und Hintergrundpruefung (PreisAlarm.kt). Das Format muss zu
/// PreisAlarmLogik passen - deren Gegenstueck steht in PreisAlarmLogikTest.kt.
void main() {
  late Directory ordner;
  late PreisAlarmDateien dateien;

  setUp(() async {
    ordner = await Directory.systemTemp.createTemp('preisalarm_test');
    dateien = PreisAlarmDateien(ordner: () async => ordner);
  });

  tearDown(() async {
    if (await ordner.exists()) await ordner.delete(recursive: true);
  });

  File datei(String name) => File('${ordner.path}${Platform.pathSeparator}$name');

  OpCard karte(String id, {String name = 'Karte'}) => OpCard(
        id: id,
        baseId: id.replaceAll(RegExp(r'-ALT\d*$'), ''),
        alt: id.contains('-ALT'),
        name: name,
        rarity: 'C',
        cardType: 'CHARACTER',
        effect: '',
      );

  CollectionEntry eintrag(OpCard k, [String ordnerId = 'default']) =>
      CollectionEntry(card: k, folderId: ordnerId, how: 'number', at: DateTime(2026, 12, 19));

  test('Beobachtung: je Karte einmal, mit Anzahl und Versionswahl, sortiert', () {
    final newgate = karte('OP17-040', name: 'Edward.Newgate');
    final zoro = karte('OP01-001', name: 'Zoro');
    final liste = PreisAlarmDateien.beobachtungAus(
      [eintrag(newgate), eintrag(zoro), eintrag(newgate, 'tausch'), eintrag(newgate)],
      const {'OP17-040': 923820, 'OP99-999': 1},
    );
    expect(liste.map((k) => k.id), ['OP01-001', 'OP17-040']);
    expect(liste[1].anzahl, 3);
    expect(liste[1].wahl, 923820);
    expect(liste[0].toJson(), {'id': 'OP01-001', 'baseId': 'OP01-001', 'name': 'Zoro', 'anzahl': 1});
    expect(liste[1].toJson()['wahl'], 923820);
  });

  test('Beobachtung: Karten mit Zielpreis kommen dazu, auch wenn sie nicht in der Sammlung liegen', () {
    final zoro = karte('OP01-001', name: 'Zoro'), nami = karte('OP01-016', name: 'Nami');
    final liste = PreisAlarmDateien.beobachtungAus(
      [eintrag(zoro)],
      const {},
      ziele: const {
        'OP01-016': Zielpreis(unterCent: 400, abCent: 450),
        'OP01-001': Zielpreis(ueberCent: 900),
        'WEG-001': Zielpreis(unterCent: 1),
      },
      karteVon: (id) => id == nami.id ? nami : null,
    );
    expect(liste.map((k) => k.toJson()), [
      {'id': 'OP01-001', 'baseId': 'OP01-001', 'name': 'Zoro', 'anzahl': 1, 'ziel': {'o': 900}},
      {'id': 'OP01-016', 'baseId': 'OP01-016', 'name': 'Nami', 'anzahl': 0, 'ziel': {'u': 400, 'ab': 450}},
    ]);
  });

  test('neuer Vergleichsstand vergisst nicht, welche Zielpreise schon gemeldet sind', () async {
    const ziele = {'OP01-016': {'k': '400/0/450', 'l': 'u', 'p': 390}};
    await datei('stand.json').writeAsString(jsonEncode({'asOf': '2026-12-18', 'preise': {'X': 1}, 'ziele': ziele}));
    await dateien.standSchreiben('2026-12-19', const {'OP01-001': 120});
    expect(jsonDecode(await datei('stand.json').readAsString()),
        {'asOf': '2026-12-19', 'preise': {'OP01-001': 120}, 'wahl': <String, Object>{}, 'ziele': ziele});
  });

  test('Einstellungen und Karten stehen in einer Datei, vollstaendig geschrieben', () async {
    expect((await dateien.einstellungen()).an, isFalse, reason: 'ohne Datei ist der Alarm aus');
    await dateien.beobachtungSchreiben(
      const PreisAlarmEinstellungen(an: true, schwelle: 2.5, auchFallend: true),
      const [BeobachteteKarte(id: 'OP01-001', baseId: 'OP01-001', name: 'Zoro', anzahl: 2)],
    );
    final roh = jsonDecode(await datei('beobachtung.json').readAsString()) as Map;
    expect(roh['v'], 1);
    expect(roh['an'], isTrue);
    expect(roh['schwelleCent'], 250);
    expect(roh['auchFallend'], isTrue);
    expect(roh['karten'], [
      {'id': 'OP01-001', 'baseId': 'OP01-001', 'name': 'Zoro', 'anzahl': 2},
    ]);
    expect(datei('beobachtung.json.tmp').existsSync(), isFalse, reason: 'Zwischendatei wurde umbenannt');

    final e = await dateien.einstellungen();
    expect(e.an, isTrue);
    expect(e.schwelle, 2.5);
    expect(e.auchFallend, isTrue);
  });

  test('die Schwelle hat eine Untergrenze und rechnet in Cent', () {
    expect(const PreisAlarmEinstellungen(schwelle: 0.001).schwelleCent, 5);
    expect(const PreisAlarmEinstellungen(schwelle: 1.234).schwelleCent, 123);
    expect(const PreisAlarmEinstellungen().mit(an: true).schwelle, 1.0);
  });

  test('Vergleichsstand mit der Version, zu der ein Preis gehoert', () async {
    await dateien.standSchreiben('2026-12-19', const {'OP01-001': 120, 'OP17-040': 7446},
        wahl: const {'OP17-040': 923820});
    final roh = jsonDecode(await datei('stand.json').readAsString());
    expect(roh, {
      'asOf': '2026-12-19',
      'preise': {'OP01-001': 120, 'OP17-040': 7446},
      'wahl': {'OP17-040': 923820},
    });
  });

  test('Meldungen lesen, kaputte Eintraege ueberspringen, Neue zaehlen', () async {
    // So schreibt sie PreisAlarmLogik.meldungen - neueste zuerst
    await datei('meldungen.json').writeAsString(jsonEncode({
      'meldungen': [
        {'datum': '2026-12-19', 'seit': '2026-12-18', 'id': 'OP01-001', 'name': 'Zoro', 'vorher': 20, 'jetzt': 150, 'anzahl': 2},
        {'kaputt': true},
        {'datum': '2026-12-17', 'seit': '', 'id': 'OP01-002', 'name': 'Nami', 'vorher': 500, 'jetzt': 300, 'anzahl': 1, 'lage': 'u', 'grenze': 350},
      ],
    }));
    final m = await dateien.meldungen();
    expect(m.map((x) => x.ziel?.text), [null, 'höchstens 3,50 €']);
    expect(m, hasLength(2));
    expect(m.first.differenz, closeTo(1.30, 1e-9));
    expect(m.first.anzahl, 2);
    expect(m.last.differenz, closeTo(-2.00, 1e-9));

    expect(PreisAlarmDateien.neue(m, await dateien.gesehen()), 2);
    await dateien.gesehenSetzen('2026-12-17');
    expect(PreisAlarmDateien.neue(m, await dateien.gesehen()), 1);
    await dateien.gesehenSetzen(m.first.datum);
    expect(PreisAlarmDateien.neue(m, await dateien.gesehen()), 0);

    await dateien.meldungenLoeschen();
    expect(await dateien.meldungen(), isEmpty);
  });

  test('kaputte Dateien ergeben Standardwerte statt eines Absturzes', () async {
    await datei('beobachtung.json').writeAsString('{kaputt');
    await datei('meldungen.json').writeAsString('[]');
    final e = await dateien.einstellungen();
    expect(e.an, isFalse);
    expect(e.schwelle, 1.0);
    expect(await dateien.meldungen(), isEmpty);
    expect(await dateien.gesehen(), '');
  });
}
