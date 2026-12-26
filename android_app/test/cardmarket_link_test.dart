import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/card_versions.dart';
import 'package:onepiece_scanner/cardmarket_link.dart';

import 'hilfe/spiel_muster.dart';

/// Links auf Cardmarket: Adresse, Filter, und welche Version sie oeffnen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Der Link, mit dem der Nutzer am 20.12.2026 zeigte, wohin der Knopf fuehren soll.
  const nutzerLink =
      'https://www.cardmarket.com/de/OnePiece/Products/Singles/The-Dominance-of-God/Loki-OP17-119-V2?sellerCountry=7';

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

  // Asien-Auflage (Ausgabe ohne Pfad), Booster-Druck V1 (Normal), Parallele V2, SP aus OP18
  // mit unsicherer V-Nummer
  final versionen = VersionsDaten.parse('''
{"asOf":"2026-12-19",
 "ausgaben":{"6492":"The World's Strongest Warriors","6723":"The World's Strongest Warriors (Asia Region Legal)","6772":"The Dominance of God"},
 "ausgabePfade":{"6492":"OP17","6772":"The-Dominance-of-God"},
 "versionen":{"OP17-040":[[904855,6723,6,[],"EdwardNewgate-OP17-040"],[904022,6492,16,[0],"EdwardNewgate-OP17-040",1],
   [904023,6492,2550,[1],"EdwardNewgate-OP17-040",2],[923820,6772,7446,[],"EdwardNewgate-OP17-040",0]]}}
''')!.von('OP17-040');
  KartenVersion version(int id) => versionen.firstWhere((v) => v.idProduct == id);

  group('Adressen', () {
    test('Angebote: genau die Produktseite aus dem Link des Nutzers', () {
      expect(CardmarketLink.angebote('The-Dominance-of-God', 'Loki-OP17-119-V2'), nutzerLink);
    });

    test('Versions-Uebersicht: Kartenteil ohne V-Zusatz', () {
      expect(CardmarketLink.versionen('Kinemon-OP02-025'),
          'https://www.cardmarket.com/de/OnePiece/Cards/Kinemon-OP02-025/Versions');
    });

    test('Final Fantasy: gesucht wird mit der Nummer der Karte, nicht mit der des Nachdrucks', () {
      // Der Nachdruck RE-137 heisst auf Cardmarket "Tifa (16-099)"
      final tifa = musterKatalog('ff').karte('RE-137')!;
      final ziel = zielFuerDruck(tifa);
      expect(ziel.url, contains('/de/FinalFantasy/Products/'));
      expect(ziel.url, contains('searchString=16-099'));
    });

    test('Suche: die Kartennummer als Suchbegriff, sauber kodiert', () {
      expect(CardmarketLink.suche('OP01-001'),
          'https://www.cardmarket.com/de/OnePiece/Products/Search?searchString=OP01-001');
      final mitSonderzeichen = Uri.parse(CardmarketLink.suche('P-001 & Co'));
      expect(mitSonderzeichen.queryParameters['searchString'], 'P-001 & Co');
      expect(mitSonderzeichen.queryParameters, hasLength(1));
    });
  });

  group('versionFuer: dieselbe Version wie der Preis', () {
    test('ohne eigene Wahl die automatische Version des Motivs', () {
      expect(versionFuer(karte('OP17-040'), versionen)!.idProduct, 904022);
      expect(versionFuer(karte('OP17-040-ALT'), versionen)!.idProduct, 904023);
    });

    test('die eigene Wahl geht vor', () {
      expect(versionFuer(karte('OP17-040'), versionen, wahl: 904855)!.idProduct, 904855);
    });

    test('eine Wahl, die es nicht mehr gibt, zaehlt nicht', () {
      expect(versionFuer(karte('OP17-040'), versionen, wahl: 111)!.idProduct, 904022);
    });

    test('ohne automatische Version das Produkt des Katalogpreises, wenn es in der Liste steht', () {
      expect(versionFuer(karte('OP17-040-ALT2', idProduct: 923820), versionen)!.idProduct, 923820);
      expect(versionFuer(karte('OP17-040-ALT2', idProduct: 999), versionen), isNull);
    });

    test('ohne Liste keine Version - der Knopf sucht dann', () {
      expect(versionFuer(karte('OP17-040', idProduct: 904022), const []), isNull);
      expect(versionFuer(karte('OP17-040-ALT2'), versionen), isNull);
    });
  });

  group('zielFuer: Produktseite, sonst Versions-Uebersicht, sonst Suche', () {
    test('Ausgabe belegt und V-Nummer sicher: die Produktseite', () {
      expect(zielFuer('OP17-040', version(904022)), (
        url: 'https://www.cardmarket.com/de/OnePiece/Products/Singles/OP17/EdwardNewgate-OP17-040-V1?sellerCountry=7',
        seite: CardmarketSeite.angebote,
      ));
      const loki = KartenVersion(
        idProduct: 923824,
        idExpansion: 6772,
        ausgabe: 'The Dominance of God',
        preis: 314.73,
        ausgabePfad: 'The-Dominance-of-God',
        kartenPfad: 'Loki-OP17-119',
        vNummer: 2,
      );
      expect(zielFuer('OP17-119', loki), (url: nutzerLink, seite: CardmarketSeite.angebote));
    });

    test('V-Nummer unsicher oder Ausgabe unbelegt: die Versions-Uebersicht', () {
      const uebersicht = 'https://www.cardmarket.com/de/OnePiece/Cards/EdwardNewgate-OP17-040/Versions';
      expect(zielFuer('OP17-040', version(923820)), (url: uebersicht, seite: CardmarketSeite.versionen));
      expect(zielFuer('OP17-040', version(904855)), (url: uebersicht, seite: CardmarketSeite.versionen));
    });

    test('ohne Version oder ohne Adressteile: die Suche', () {
      const suche = 'https://www.cardmarket.com/de/OnePiece/Products/Search?searchString=OP17-040';
      expect(zielFuer('OP17-040', null), (url: suche, seite: CardmarketSeite.suche));
      const alt = KartenVersion(idProduct: 904022, idExpansion: 6492, ausgabe: 'x', preis: 0.16);
      expect(zielFuer('OP17-040', alt), (url: suche, seite: CardmarketSeite.suche));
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
      expect(await CardmarketLink.oeffnen(nutzerLink), isTrue);
      expect(aufrufe.single.method, 'oeffnen');
      expect((aufrufe.single.arguments as Map)['url'], nutzerLink);

      messenger.setMockMethodCallHandler(kanal, (call) async => false);
      expect(await CardmarketLink.oeffnen(nutzerLink), isFalse);
    });

    test('ohne Kanal oder bei einem Fehler: false statt Absturz', () async {
      expect(await CardmarketLink.oeffnen('https://www.cardmarket.com/'), isFalse);
      messenger.setMockMethodCallHandler(kanal, (call) async => throw PlatformException(code: 'X'));
      expect(await CardmarketLink.oeffnen('https://www.cardmarket.com/'), isFalse);
    });
  });
}
