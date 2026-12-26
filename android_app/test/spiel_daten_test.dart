import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_daten.dart';

import 'hilfe/spiel_muster.dart';

/// Laden und Abgleichen der Spieldaten gegen einen Server auf diesem Rechner.
void main() {
  late HttpServer server;
  late Directory ordner;
  late Map<String, Map<String, List<int>>> dateien;
  late Map<String, Object> index;
  final abrufe = <String>[];

  setUp(() async {
    ordner = Directory.systemTemp.createTempSync('spiel_daten_');
    dateien = {'mtg': musterDateien('mtg'), 'fw': musterDateien('fw')};
    index = musterIndex(dateien);
    abrufe.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((anfrage) async {
      final pfad = anfrage.uri.path;
      abrufe.add(pfad);
      final antwort = anfrage.response;
      if (pfad == '/index.json') {
        antwort.add(utf8.encode(jsonEncode(index)));
      } else if (pfad == '/mtg/verlauf/set-CON.json') {
        antwort.write(jsonEncode({
          'dates': ['2026-12-25', '2026-12-26'],
          'prices': {'CON-1': [200, 300]},
        }));
      } else {
        final teile = pfad.split('/');
        final inhalt = dateien[teile[1]]?[teile[2].replaceAll('.json.gz', '')];
        inhalt == null ? antwort.statusCode = 404 : antwort.add(inhalt);
      }
      await antwort.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    ordner.deleteSync(recursive: true);
  });

  SpielLager lager([Spiel spiel = Spiel.magic]) =>
      SpielLager(spiel, basis: 'http://127.0.0.1:${server.port}', ordner: () async => ordner);

  test('erstes Mal: alles laden, danach liegt es auf dem Geraet', () async {
    final l = lager();
    expect(await l.hatKatalog(), isFalse);
    final schritte = <(int, int)>[];
    final a = await l.abgleichen(fortschritt: (g, von) => schritte.add((g, von)));
    expect(a.fehler, isNull);
    expect(a.neu, {SpielDatei.katalog, SpielDatei.preise, SpielDatei.meta, SpielDatei.precons});
    final gesamt = dateien['mtg']!.values.fold(0, (s, b) => s + b.length);
    expect(schritte.last, (gesamt, gesamt));

    final neu = lager();
    expect(await neu.hatKatalog(), isTrue);
    expect((await neu.katalog())!.karte('CMM-396')!.name, 'Sol Ring');
    expect((await neu.preise())!.byCardId['CMM-396'], 1.5);
    expect((await neu.meta())!.formate.map((f) => f.id), ['CMD', 'MO']);
    expect((await neu.precons())!.length, 2);
    expect(await neu.versionen(), isNull);
  });

  test('Preisverlauf: ein Set wird unter seinem Dateinamen geholt und gemerkt', () async {
    expect(await lager().historie.laden('CON'), isNotNull);
    expect(abrufe, ['/mtg/verlauf/set-CON.json']);
    expect(await lager().historie.laden('CON'), isNotNull);
    expect(abrufe, hasLength(1), reason: 'die gespeicherte Datei ist noch frisch');
    expect(await lager().historie.laden('XYZ'), isNull);
  });

  test('danach nur, was sich geaendert hat', () async {
    await lager().abgleichen();
    abrufe.clear();
    expect((await lager().abgleichen()).neu, isEmpty);
    expect(abrufe, ['/index.json']);

    dateien['mtg']!['preise'] = gepackt({'asOf': '2026-12-27', 'prices': {'CMM-396': 1.8}});
    index = musterIndex(dateien);
    abrufe.clear();
    expect((await lager().abgleichen()).neu, {SpielDatei.preise});
    expect(abrufe, ['/index.json', '/mtg/preise.json.gz']);
    expect((await lager().preise())!.asOf, '2026-12-27');
  });

  test('falsche Pruefsumme: der alte Stand bleibt', () async {
    await lager().abgleichen();
    dateien['mtg']!['preise'] = gepackt({'asOf': '2026-12-27', 'prices': {'CMM-396': 1.8}});
    index = musterIndex(dateien);
    dateien['mtg']!['preise'] = dateien['mtg']!['preise']!.sublist(0, 40);
    final a = await lager().abgleichen();
    expect(a.neu, isEmpty);
    expect(a.fehler, contains('unvollständig'));
    expect((await lager().preise())!.asOf, '2026-12-26');
  });

  test('Katalog in einem neueren Format wird nicht uebernommen', () async {
    await lager().abgleichen();
    dateien['mtg']!['katalog'] = gepackt({...musterKataloge['mtg']!, 'v': 2});
    index = musterIndex(dateien);
    final a = await lager().abgleichen();
    expect(a.fehler, contains('aktualisiere zuerst die App'));
    expect((await lager().katalog())!.karten, isNotEmpty);
  });

  test('passtZurApp liest nur den Anfang', () {
    final gut = Uint8List.fromList(musterDateien('mtg')['katalog']!);
    expect(SpielLager.passtZurApp(SpielDatei.katalog, gut), isTrue);
    // Ein grosser Katalog: nur die ersten 1024 Bytes gehen in den Entpacker
    final viel = Uint8List.fromList(gepackt({'v': 1, 'x': List.generate(60000, (i) => '$i-${i * 7919 % 100003}')}));
    expect(viel.length, greaterThan(100000));
    expect(SpielLager.passtZurApp(SpielDatei.katalog, viel), isTrue);
    expect(SpielLager.passtZurApp(SpielDatei.katalog, Uint8List.fromList(gepackt({'v': 2}))), isFalse);
    expect(SpielLager.passtZurApp(SpielDatei.katalog, Uint8List.fromList([1, 2, 3])), isFalse);
    expect(SpielLager.passtZurApp(SpielDatei.preise, Uint8List.fromList([1, 2, 3])), isTrue);
  });

  test('verwerfen beginnt von vorn, auch wenn eine Datei kaputt ist', () async {
    await lager().abgleichen();
    File('${ordner.path}${Platform.pathSeparator}katalog.json.gz').writeAsBytesSync([1, 2, 3]);
    expect(await lager().katalog(), isNull);
    await lager().verwerfen();
    expect(await lager().hatKatalog(), isFalse);
    expect((await lager().abgleichen()).neu, contains(SpielDatei.katalog));
    expect(await lager().katalog(), isNotNull);
  });

  test('noch keine Daten, fehlende Datei, kein Netz: verstaendliche Meldung', () async {
    expect((await lager(Spiel.pokemon).abgleichen()).fehler, contains('noch keine Daten'));
    dateien['mtg']!.remove('meta');
    final a = await lager().abgleichen();
    expect(a.fehler, contains('404'));
    expect(a.neu, contains(SpielDatei.katalog)); // was vorher ankam, bleibt
    final ohne = SpielLager(Spiel.magic, basis: 'http://127.0.0.1:9', ordner: () async => ordner);
    expect((await ohne.abgleichen()).fehler, contains('Internet'));
  });

  test('zwei Abgleiche zugleich sind einer', () async {
    final l = lager();
    final beide = await Future.wait([l.abgleichen(), l.abgleichen()]);
    expect(identical(beide[0], beide[1]), isTrue);
    expect(abrufe.where((p) => p == '/index.json'), hasLength(1));
  });

  test('Fusion World bringt Cardmarket-Versionen mit', () async {
    await lager(Spiel.fusionWorld).abgleichen();
    final v = await lager(Spiel.fusionWorld).versionen();
    expect(v!.von('FB01-001'), hasLength(2));
  });
}
