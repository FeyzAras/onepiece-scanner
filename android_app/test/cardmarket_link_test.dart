import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/card_versions.dart';
import 'package:onepiece_scanner/cardmarket_link.dart';

/// Links auf Cardmarket: Adresse, Filter, und welche Version sie oeffnen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  OpCard karte(String id, {int? idProduct}) => OpCard(
        id: id,
        baseId: 'OP17-040',
        alt: id != 'OP17-040',
        name: 'Edward.Newgate',
        rarity: 'R',
        cardType: 'CHARACTER',
        effect: '',
        price: idProduct == null
            ? null
            : CardPrice(
                amount: 0.16,
                currency: 'EUR',
                basis: 'trend',
                source: 'cardmarket',
                asOf: '2026-12-19',
                idProduct: idProduct,
              ),
      );

  // Booster-Druck (Normal), Parallele, Asien-Auflage ohne Motiv, SP aus OP18
  final versionen = VersionsDaten.parse('''
{"asOf":"2026-12-19",
 "ausgaben":{"6492":"The World's Strongest Warriors","6723":"The World's Strongest Warriors (Asia Region Legal)","6772":"The Dominance of God"},
 "versionen":{"OP17-040":[[904855,6723,6],[904022,6492,16,[0]],[904023,6492,2550,[1]],[923820,6772,7446]]}}
''')!.von('OP17-040');

  group('Adressen', () {
    test('Angebote: Produktseite, nur Verkaeufer aus Deutschland (7)', () {
      expect(CardmarketLink.angebote(690368),
          'https://www.cardmarket.com/de/OnePiece/Products?idProduct=690368&sellerCountry=7');
    });

    test('Suche: die Kartennummer als Suchbegriff, sauber kodiert', () {
      expect(CardmarketLink.suche('OP01-001'),
          'https://www.cardmarket.com/de/OnePiece/Products/Search?searchString=OP01-001');
      final mitSonderzeichen = Uri.parse(CardmarketLink.suche('P-001 & Co'));
      expect(mitSonderzeichen.queryParameters['searchString'], 'P-001 & Co');
      expect(mitSonderzeichen.queryParameters, hasLength(1));
    });
  });

  group('produktFuer: dieselbe Version wie der Preis', () {
    test('ohne eigene Wahl die automatische Version des Motivs', () {
      expect(produktFuer(karte('OP17-040'), versionen), 904022);
      expect(produktFuer(karte('OP17-040-ALT'), versionen), 904023);
    });

    test('die eigene Wahl geht vor', () {
      expect(produktFuer(karte('OP17-040'), versionen, wahl: 904855), 904855);
    });

    test('eine Wahl, die es nicht mehr gibt, zaehlt nicht', () {
      expect(produktFuer(karte('OP17-040'), versionen, wahl: 111), 904022);
    });

    test('ohne Versionsliste die Version aus dem Katalogpreis', () {
      expect(produktFuer(karte('OP17-040', idProduct: 904022), const []), 904022);
      expect(produktFuer(karte('OP17-040', idProduct: 904022), const [], wahl: 904855), 904022,
          reason: 'ohne Liste ist die Wahl nicht pruefbar - der Preis kommt dann auch aus dem Katalog');
    });

    test('Motiv ohne zugeordnete Version und ohne Preis: null, dann wird gesucht', () {
      expect(produktFuer(karte('OP17-040-ALT2'), versionen), isNull);
      expect(produktFuer(karte('OP17-040-ALT2'), const []), isNull);
    });
  });

  group('oeffnen', () {
    const kanal = MethodChannel('de.feyzaras.onepiece_scanner/links');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(kanal, null));

    test('gibt die Adresse an den Kanal und meldet, ob ein Browser sie zeigt', () async {
      final aufrufe = <MethodCall>[];
      messenger.setMockMethodCallHandler(kanal, (call) async {
        aufrufe.add(call);
        return true;
      });
      expect(await CardmarketLink.oeffnen(CardmarketLink.angebote(904022)), isTrue);
      expect(aufrufe.single.method, 'oeffnen');
      expect((aufrufe.single.arguments as Map)['url'], contains('idProduct=904022'));

      messenger.setMockMethodCallHandler(kanal, (call) async => false);
      expect(await CardmarketLink.oeffnen(CardmarketLink.angebote(904022)), isFalse);
    });

    test('ohne Kanal oder bei einem Fehler: false statt Absturz', () async {
      expect(await CardmarketLink.oeffnen('https://www.cardmarket.com/'), isFalse);
      messenger.setMockMethodCallHandler(kanal, (call) async => throw PlatformException(code: 'X'));
      expect(await CardmarketLink.oeffnen('https://www.cardmarket.com/'), isFalse);
    });
  });
}
