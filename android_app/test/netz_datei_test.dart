import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/deck_model.dart';
import 'package:onepiece_scanner/netz_datei.dart';
import 'package:onepiece_scanner/price_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Laden, Ablegen und Wiederfinden der Tagesdaten von One Piece - gegen einen echten Server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory ordner;
  late HttpServer server;
  late List<int> antwort;
  var status = 200;

  setUp(() async {
    // Der Testrahmen ersetzt HttpClient durch einen, der immer 400 antwortet
    HttpOverrides.global = null;
    ordner = await Directory.systemTemp.createTemp('netz_datei_');
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) {
      r.response.statusCode = status;
      r.response.add(antwort);
      r.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await ordner.delete(recursive: true);
  });

  String url(String name) => 'http://127.0.0.1:${server.port}/$name';
  File datei(String name) => File('${ordner.path}${Platform.pathSeparator}$name');

  NetzDatei<String> einfach() => NetzDatei<String>(
        url: url('x.json'),
        name: 'x.json',
        parse: _nurText,
        ordner: () async => ordner,
      );

  test('Unveraendert heisst null, geaendert liefert den neuen Stand', () async {
    antwort = utf8.encode('{"t":"Pokémon"}');
    expect(await einfach().abrufen(), 'Pokémon');
    final zeit = datei('x.json').lastModifiedSync();
    expect(await einfach().abrufen(), isNull, reason: 'nichts Neues');
    expect(datei('x.json').lastModifiedSync(), zeit, reason: 'und nichts geschrieben');
    antwort = utf8.encode('{"t":"Pokémos"}');
    expect(await einfach().abrufen(), 'Pokémos', reason: 'gleich lang, aber anders');
    expect(await einfach().vorhanden(), 'Pokémos');
  });

  test('Unbrauchbare Antwort laesst den alten Stand stehen', () async {
    antwort = utf8.encode('{"t":"gut"}');
    await einfach().abrufen();
    antwort = utf8.encode('<html>Bitte anmelden</html>');
    expect(await einfach().abrufen(), isNull);
    antwort = [0xff, 0xfe, 0x00];
    expect(await einfach().abrufen(), isNull);
    status = 404;
    expect(await einfach().abrufen(), isNull);
    expect(await einfach().gespeichert(), 'gut');
    expect(datei('x.json.tmp').existsSync(), isFalse);
  });

  test('Kein beschreibbarer Ordner: Die Daten gelten trotzdem', () async {
    antwort = utf8.encode('{"t":"da"}');
    final ohne = NetzDatei<String>(
      url: url('x.json'),
      name: 'x.json',
      parse: _nurText,
      ordner: () async => throw const FileSystemException('nein'),
    );
    expect(await ohne.abrufen(), 'da');
    expect(await ohne.gespeichert(), isNull);
  });

  test('Preise: laden, ablegen, der alte Zwischenspeicher verschwindet', () async {
    SharedPreferences.setMockInitialValues({'prices_cache_v1': 'x' * 100, 'decks_cache_v1': 'y' * 100, 'collection_v2': 'bleibt'});
    antwort = utf8.encode(jsonEncode({'asOf': '2026-12-26', 'prices': {'OP01-001': 1.87}}));
    final store = PriceStore(url: url('prices.json'), ordner: () async => ordner);
    expect((await store.abrufen())!.byCardId['OP01-001'], 1.87);
    expect((await store.gespeichert())!.asOf, '2026-12-26');
    await PriceStore.altenZwischenspeicherLeeren();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'collection_v2'});
  });

  test('Mitgelieferte Dateien: Katalog und Decklisten kommen aus dem anderen Isolate zurueck', () async {
    final matcher = await NetzDatei.ausAsset('assets/cards.json', CardMatcher.ausJson);
    expect(matcher!.byId('OP01-001'), isNotNull);
    final decks = await DeckStore(ordner: () async => ordner).vorhanden();
    expect(decks!.decks, isNotEmpty);
    expect(await NetzDatei.ausAsset('assets/gibtesnicht.json', CardMatcher.ausJson), isNull);
  });
}

String? _nurText(String roh) {
  try {
    return (jsonDecode(roh) as Map)['t'] as String;
  } catch (_) {
    return null;
  }
}
