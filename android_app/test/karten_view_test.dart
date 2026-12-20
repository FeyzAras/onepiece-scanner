import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/card_versions.dart';
import 'package:onepiece_scanner/karten_details.dart';
import 'package:onepiece_scanner/karten_view.dart';

/// Der Reiter "Karten" in Handygroesse: suchen, sortieren, filtern, Details oeffnen.
void main() {
  OpCard karte(String id, String name, {String rarity = 'C', List<String> produktSets = const [], int? idProduct}) {
    final baseId = id.replaceAll(RegExp(r'-ALT\d*$'), '');
    return OpCard(
      id: id,
      baseId: baseId,
      alt: id != baseId,
      name: name,
      rarity: rarity,
      cardType: 'CHARACTER',
      colors: const ['Red'],
      produktSets: produktSets,
      effect: 'Wenn diese Karte gespielt wird, ziehe 1 Karte.',
      price: idProduct == null
          ? null
          : CardPrice(
              amount: 12.00,
              currency: 'EUR',
              basis: 'trend',
              source: 'cardmarket',
              asOf: '2026-12-19',
              idProduct: idProduct,
            ),
    );
  }

  // Was "Angebote aus Deutschland" an den Browser-Kanal gibt
  const linkKanal = MethodChannel('de.feyzaras.onepiece_scanner/links');
  late List<String> geoeffnet;
  setUp(() {
    geoeffnet = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(linkKanal, (call) async {
      geoeffnet.add('${(call.arguments as Map)['url']}');
      return true;
    });
  });
  tearDown(() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(linkKanal, null));

  final katalog = [
    karte('OP01-001', 'Alte Karte'),
    karte('OP18-001', 'Teure Karte', rarity: 'SR', idProduct: 912345),
    karte('OP18-001-ALT', 'Teure Karte', rarity: 'SR'),
    karte('OP18-002', 'Billige Karte'),
    karte('OP18-003', 'Mittlere Karte', rarity: 'UC'),
    karte('OP17-040-ALT2', 'Display Karte', rarity: 'SR', produktSets: const ['OP18']),
    karte('OP18-004', 'Ohne Preis'),
  ];
  const preise = {
    'OP01-001': 0.50,
    'OP18-001': 12.00,
    'OP18-001-ALT': 80.00,
    'OP18-002': 0.10,
    'OP18-003': 1.50,
    'OP17-040-ALT2': 40.00,
  };
  // OP18-001: eine Version mit Produktseite. OP18-002: zwei Versionen, V-Nummer unsicher.
  final versionen = VersionsDaten.parse('''
{"asOf":"2026-12-19",
 "ausgaben":{"6772":"The Dominance of God"},
 "ausgabePfade":{"6772":"The-Dominance-of-God"},
 "versionen":{
   "OP18-001":[[912345,6772,1200,[0],"Teure-Karte-OP18-001"]],
   "OP18-002":[[912350,6772,10,[0],"Billige-Karte-OP18-002",0],[912351,6772,900,[],"Billige-Karte-OP18-002",0]]
 }}
''')!;

  late List<OpCard> aufgenommen;

  Future<void> aufbauen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    aufgenommen = [];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        body: KartenView(
          umgebung: KartenUmgebung(
            katalog: katalog,
            motiveVon: (k) => katalog.where((x) => x.baseId == k.baseId).toList(),
            preisVon: (k) => preise[k.id] ?? 0,
            versionenVon: (k) => versionen.von(k.baseId),
            besitzVon: (k) => k.id == 'OP18-003' ? 2 : 0,
            preisStand: '2026-12-19',
            hinzufuegen: (k) async => aufgenommen.add(k),
          ),
        ),
      ),
    ));
  }

  testWidgets('"op18" zeigt alle OP-18-Karten, auch die aus dem Display, nach Preis sortierbar', (tester) async {
    await aufbauen(tester);
    expect(find.text('7 Karten'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'op18');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('6 von 7'), findsOneWidget);
    expect(find.text('Alte Karte'), findsNothing);
    expect(find.text('Display Karte'), findsOneWidget);

    await tester.tap(find.text('Nummer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preis aufsteigend'));
    await tester.pumpAndSettle();
    expect(find.text('Preis ↑'), findsOneWidget);

    double oben(String name) => tester.getTopLeft(find.text(name).first).dy;
    expect(oben('Billige Karte'), lessThan(oben('Mittlere Karte')));
    expect(oben('Mittlere Karte'), lessThan(oben('Display Karte')));
    expect(oben('Display Karte'), lessThan(oben('Ohne Preis')), reason: 'ohne Preis immer ans Ende');
    expect(find.text('×2'), findsOneWidget, reason: 'Besitz an der Zeile');
  });

  testWidgets('Filter: Preisspanne von 1 Euro an', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    final von = find.widgetWithText(TextField, 'von');
    await tester.ensureVisible(von);
    await tester.enterText(von, '1');
    await tester.ensureVisible(find.text('Anwenden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anwenden'));
    await tester.pumpAndSettle();
    expect(find.text('4 von 7'), findsOneWidget);
    expect(find.text('Filter · 1'), findsOneWidget);
    expect(find.text('Billige Karte'), findsNothing);

    await tester.tap(find.text('Filter löschen'));
    await tester.pumpAndSettle();
    expect(find.text('7 Karten'), findsOneWidget);
  });

  testWidgets('Set waehlen grenzt ein und laesst sich wieder loeschen', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Alle Sets'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(ListTile), matching: find.text('OP18')));
    await tester.pumpAndSettle();
    expect(find.text('6 von 7'), findsOneWidget);
    // Die SP-Karte hat eine fremde Nummer - die Zeile sagt, woher sie stammt
    expect(find.text('aus OP18'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('7 Karten'), findsOneWidget);
  });

  testWidgets('Details: Motive, Preis, Zur Sammlung', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Teure Karte').first);
    await tester.pumpAndSettle();
    expect(find.text('2 Motive dieser Nummer'), findsOneWidget);
    expect(find.text('Cardmarket Trend · Stand 2026-12-19'), findsOneWidget);
    // Zum anderen Motiv wechseln
    await tester.tap(find.text('Parallele'));
    await tester.pumpAndSettle();
    expect(find.text('80,00 €'), findsWidgets);
    await tester.tap(find.text('Zur Sammlung'));
    await tester.pumpAndSettle();
    expect(aufgenommen.single.id, 'OP18-001-ALT');
  });

  testWidgets('Details: Angebote aus Deutschland, ohne bekannte Version die Suche', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Teure Karte').first);
    await tester.pumpAndSettle();
    expect(find.text('Cardmarket · Verkäufer aus Deutschland · The Dominance of God'), findsOneWidget);
    await tester.ensureVisible(find.text('Angebote aus Deutschland'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Angebote aus Deutschland'));
    await tester.pumpAndSettle();
    expect(geoeffnet, [
      'https://www.cardmarket.com/de/OnePiece/Products/Singles/The-Dominance-of-God/Teure-Karte-OP18-001?sellerCountry=7',
    ]);

    // Die Parallele hat hier keine Cardmarket-Version - dann wird nach der Nummer gesucht
    await tester.tap(find.text('Parallele'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Auf Cardmarket suchen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auf Cardmarket suchen'));
    await tester.pumpAndSettle();
    expect(geoeffnet.last, 'https://www.cardmarket.com/de/OnePiece/Products/Search?searchString=OP18-001');
  });

  testWidgets('Details: unsichere V-Nummer oeffnet die Uebersicht aller Versionen', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Billige Karte').first);
    await tester.pumpAndSettle();
    expect(find.text('2 Versionen auf Cardmarket'), findsOneWidget);
    expect(find.text('Seite dieser Version nicht sicher bekannt – dort die Version aus The Dominance of God wählen'),
        findsOneWidget);
    await tester.ensureVisible(find.text('Alle Versionen auf Cardmarket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alle Versionen auf Cardmarket'));
    await tester.pumpAndSettle();
    const uebersicht = 'https://www.cardmarket.com/de/OnePiece/Cards/Billige-Karte-OP18-002/Versions';
    expect(geoeffnet, [uebersicht]);

    // Das Symbol der teuren Version fuehrt ebenso auf die Uebersicht
    await tester.ensureVisible(find.byKey(const ValueKey('angebote-912351')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('angebote-912351')));
    await tester.pumpAndSettle();
    expect(geoeffnet, [uebersicht, uebersicht]);
  });
}
