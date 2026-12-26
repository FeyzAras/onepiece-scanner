import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/deck_details.dart';
import 'package:onepiece_scanner/deck_model.dart';
import 'package:onepiece_scanner/decks_view.dart';
import 'package:onepiece_scanner/meta_model.dart';
import 'package:onepiece_scanner/meta_view.dart';
import 'package:onepiece_scanner/my_decks.dart';
import 'package:onepiece_scanner/my_decks_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Der Reiter "Decks" mit waehlbarer Quelle - in Handygroesse (360 dp breit).
void main() {
  OpCard karte(String id, String name, {String typ = 'CHARACTER', List<String> farben = const ['Red']}) =>
      OpCard(id: id, baseId: id, alt: false, name: name, rarity: 'R', cardType: typ, effect: '', colors: farben);

  final karten = [
    karte('OP18-001', 'Luffy', typ: 'LEADER'),
    karte('OP18-021', 'Franky', typ: 'LEADER', farben: ['Blue', 'Purple']),
    karte('OP18-041', 'Buggy', typ: 'LEADER', farben: ['Blue']),
    karte('OP18-010', 'Zoro'),
    karte('OP18-011', 'Nami'),
  ];
  final katalog = {for (final k in karten) k.id: k};

  final meta = MetaDaten.parse('''
{"stand":"2026-12-26","minPartien":30,"namen":{"OP19-001":"Ganz Neu"},"sets":[
 {"set":"OP18","von":"2026-11-16","bis":"2026-12-23","turniere":2,"spieler":120,"leader":[
  {"l":"OP18-001","st":"S","n":40,"a":0.33,"s":60,"v":40,"e":1,"t":4,"g":[["OP18-021",12,4],["OP19-001",1,2]]},
  {"l":"OP18-021","st":"B","n":50,"a":0.41,"s":50,"v":50,"e":0,"t":2,"g":[]},
  {"l":"OP19-001","n":2,"a":0.02,"s":3,"v":1,"e":1,"t":1}],
  "liste":[{"id":"abc","n":"Weekly Cup","d":"2026-12-23","z":76,"t":[[1,"OP18-021",7,0],[2,"OP19-001",6,1]]},
           {"id":"def","n":"Monthly","d":"2026-12-20","z":44,"t":[[1,"OP18-001",7,0]]}]},
 {"set":"OP17","von":"2026-08-01","bis":"2026-11-10","turniere":1,"spieler":30,"leader":[
  {"l":"OP18-041","st":"A","n":9,"a":0.2,"s":20,"v":15}],"liste":[]}]}''')!;

  final decks = DeckData.parse('''
{"updatedAt":"2026-12-25","decks":[
 {"n":"Rot Luffy","l":"OP18-001","d":"12/20/2026","r":"Spain","p":"Ana","pl":"1st","t":"Regional","h":"Bandai","s":"OP18","f":"en","w":30,"c":"1xOP18-001 4xOP18-010"},
 {"n":"Franky","l":"OP18-021","d":"12/18/2026","p":"Ben","pl":"2nd","t":"StoreTC","h":"LGS(40)","s":"OP18","f":"en","w":7,"c":"1xOP18-021 1xOP18-011"},
 {"n":"Buggy JP","l":"OP18-041","d":"12/17/2026","p":"Kenji","pl":"1st","t":"Flagship","h":"Shop","s":"OP18","f":"jp","w":10,"c":"1xOP18-041 4xOP18-011"}],
 "ranglisten":[
  {"s":"OP18","f":"en","von":"2026-11-16","bis":"2026-12-20","n":2,"t":2,"r":[
   {"l":"OP18-021","n":5,"p":60,"e":3,"t":4,"a":0.5,"st":"S"},{"l":"OP18-001","n":4,"p":40,"e":1,"t":2,"a":0.4,"st":"A"}]},
  {"s":"OP18","f":"jp","von":"2026-11-10","bis":"2026-12-17","n":1,"t":1,"r":[{"l":"OP18-041","n":1,"p":10,"e":1,"t":1,"a":1,"st":"S"}]}]}''')!;

  const kanal = MethodChannel('de.feyzaras.onepiece_scanner/links');
  late List<String> geoeffnet;
  late MeineDecks meineDecks;
  late List<Map<String, int>> gewuenscht;

  Future<void> aufbauen(
    WidgetTester tester, {
    Map<String, int> besitz = const {},
    MetaDaten? m,
    DeckData? d,
    bool leer = false,
    bool laedt = false,
    double schrift = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    meineDecks = MeineDecks();
    gewuenscht = [];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(schrift)),
        child: child!,
      ),
      home: Scaffold(
        body: DecksView(
          data: leer ? null : d ?? decks,
          meta: leer ? null : m ?? meta,
          loading: laedt,
          ownedCount: (id) => besitz[id] ?? 0,
          cardOf: (id) => katalog[id],
          onRefresh: () {},
          aufWunschliste: gewuenscht.add,
          umgebung: DeckUmgebung(
            decks: meineDecks,
            matcher: CardMatcher(karten),
            besitzZurNummer: (id) => besitz[id] ?? 0,
            aufWunschliste: gewuenscht.add,
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    geoeffnet = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(kanal, (call) async {
      geoeffnet.add('${(call.arguments as Map)['url']}');
      return true;
    });
  });
  tearDown(() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(kanal, null));

  double oben(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;
  Future<void> tippe(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('Tierlist: beste oben, auch ohne eigene Karten, mit Rang und Stufe', (tester) async {
    await aufbauen(tester);
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(oben(tester, 'Luffy'), lessThan(oben(tester, 'Franky')));
    expect(find.text('60,0 %'), findsOneWidget);
    expect(find.text('100 Partien'), findsNWidgets(2));
    expect(find.text('Die stärksten Leader'), findsOneWidget);
    expect(find.textContaining('OP18: 2 Turniere, 120 Spieler'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Ohne Rang · unter 30 Partien'), findsOneWidget);
    expect(find.text('Ganz Neu'), findsOneWidget, reason: 'Name aus der Quelle, der Katalog kennt die Karte nicht');
  });

  testWidgets('Sortierung "Vorhanden": baubare Decks zuerst, der Rang bleibt sichtbar', (tester) async {
    await aufbauen(tester, besitz: {'OP18-021': 1, 'OP18-011': 1});
    await tippe(tester, find.byTooltip('Sortieren'));
    await tester.tap(find.text('Karten vorhanden, dann Rangliste'));
    await tester.pumpAndSettle();
    expect(find.text('Komplett vorhanden'), findsOneWidget);
    expect(oben(tester, 'Franky'), lessThan(oben(tester, 'Luffy')));
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('du hast 2 von 2 Karten'), findsOneWidget);
  });

  testWidgets('Quelle wechseln: andere Rangliste, und die Wahl bleibt gespeichert', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Quelle: Limitless'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OnePieceTopDecks'));
    await tester.pumpAndSettle();
    expect(find.text('Quelle: OnePieceTopDecks'), findsOneWidget);
    expect(oben(tester, 'Franky'), lessThan(oben(tester, 'Luffy')), reason: 'hier steht Franky vorn');
    expect((await SharedPreferences.getInstance()).getString('meta_quelle'), 'topdecks');

    await tippe(tester, find.text('Englisch'));
    expect(find.text('Buggy'), findsOneWidget);
    expect(find.text('Luffy'), findsNothing);
  });

  testWidgets('gespeicherte Quelle gilt beim naechsten Start', (tester) async {
    SharedPreferences.setMockInitialValues({'meta_quelle': 'topdecks'});
    await aufbauen(tester);
    await tester.pumpAndSettle();
    expect(find.text('Quelle: OnePieceTopDecks'), findsOneWidget);
  });

  testWidgets('gesperrte Seiten oeffnen sich im Browser, mit dem gezeigten Set', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Quelle: Limitless'));
    await tester.pumpAndSettle();
    for (final name in ['EGMAN · Turniere', 'OPlayTCG', 'TCG Matchmaking']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }
    expect(geoeffnet, [
      'https://deckbuilder.egmanevents.com/optcg/tournaments?format=OP18',
      'https://oplaytcg.com/de/meta-stats',
      'https://stats.tcgmatchmaking.com/decklist',
    ]);
  });

  testWidgets('Set und Leader waehlen, Farbe filtern, alles zuruecksetzen', (tester) async {
    await aufbauen(tester);
    await tippe(tester, find.byTooltip('Set wählen'));
    expect(find.text('OP18 · aktuell'), findsOneWidget);
    await tester.tap(find.text('OP17'));
    await tester.pumpAndSettle();
    expect(find.text('Buggy'), findsOneWidget);
    await tippe(tester, find.byTooltip('Set wählen'));
    await tester.tap(find.text('OP18 · aktuell'));
    await tester.pumpAndSettle();

    await tippe(tester, find.byTooltip('Nur einen Leader zeigen'));
    await tester.tap(find.text('OP18-021 · Platz 2'));
    await tester.pumpAndSettle();
    expect(find.text('#1'), findsNothing);
    expect(find.text('#2'), findsOneWidget);

    await tippe(tester, find.byTooltip('Farbe und eigene Karten'));
    await tester.tap(find.text('Rot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anwenden'));
    await tester.pumpAndSettle();
    expect(find.text('Nichts passt zu Suche und Filtern.'), findsOneWidget, reason: 'Franky ist nicht rot');
    await tippe(tester, find.text('Alles zurücksetzen'));
    expect(find.text('#1'), findsOneWidget);
  });

  testWidgets('Suche nach Leader', (tester) async {
    await aufbauen(tester);
    await tester.enterText(find.byType(TextField), 'frank');
    await tester.pumpAndSettle();
    expect(find.text('Franky'), findsOneWidget);
    expect(find.text('Luffy'), findsNothing);
    await tester.tap(find.byTooltip('Suche leeren'));
    await tester.pumpAndSettle();
    expect(find.text('Luffy'), findsOneWidget);
  });

  testWidgets('Leader-Blatt: Bilanz, Gegner und Decklisten; daraus ein eigenes Deck', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Luffy'));
    await tester.pumpAndSettle();
    expect(find.text('Platz 1 in OP18'), findsOneWidget);
    expect(find.textContaining('60 Siege, 40 Niederlagen'), findsOneWidget);
    expect(find.text('Franky · OP18-021'), findsOneWidget);
    expect(find.text('12:4'), findsOneWidget);
    expect(find.text('75 %'), findsOneWidget);
    expect(find.text('Decklisten · 1'), findsOneWidget);

    await tippe(tester, find.text('Rot Luffy'));
    expect(find.text('Es fehlen 5 Karten'), findsOneWidget);
    await tester.tap(find.text('5 fehlende Karten auf die Wunschliste'));
    expect(gewuenscht.single, {'OP18-001': 1, 'OP18-010': 4});

    await tester.tap(find.text('Als eigenes Deck übernehmen'));
    await tester.pumpAndSettle();
    expect(meineDecks.decks.single.name, 'Rot Luffy (Ana)');
    expect(find.byType(DeckEditorSeite), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Platz 1 in OP18'), findsNothing, reason: 'die Blaetter darunter sind zu');
    expect(find.text('Meine Decks (1)'), findsOneWidget);
  });

  testWidgets('Decks: nach Leader gruppiert, auch bei Quelle Limitless', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Decks').first);
    await tester.pumpAndSettle();
    expect(find.byType(DeckKachel), findsNWidgets(2));
    expect(find.text('#1 · Luffy · OP18-001'), findsOneWidget);
    expect(oben(tester, 'Rot Luffy'), lessThan(oben(tester, 'Franky')));
    expect(find.textContaining('Decklisten von onepiecetopdecks.com'), findsOneWidget);

    await tippe(tester, find.byTooltip('Sortieren'));
    await tester.tap(find.text('Neueste zuerst'));
    await tester.pumpAndSettle();
    expect(find.text('20.12.2026'), findsOneWidget);
  });

  testWidgets('Turniere: Online mit den ersten acht, vor Ort mit Decks', (tester) async {
    await aufbauen(tester);
    await tester.tap(find.text('Turniere'));
    await tester.pumpAndSettle();
    expect(find.text('23.12.2026 · 76 Spieler'), findsOneWidget);
    expect(find.text('Bestes Deck: Franky'), findsOneWidget);
    await tester.tap(find.text('Weekly Cup'));
    await tester.pumpAndSettle();
    expect(find.text('7–0'), findsOneWidget);
    expect(find.text('Ganz Neu'), findsOneWidget);
    await tester.tap(find.text('Alle Ergebnisse auf Limitless'));
    await tester.pumpAndSettle();
    expect(geoeffnet, ['https://play.limitlesstcg.com/tournament/abc/standings']);
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Quelle: Limitless'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OnePieceTopDecks'));
    await tester.pumpAndSettle();
    expect(find.text('Regional · Bandai'), findsOneWidget);
    await tester.tap(find.text('Regional · Bandai'));
    await tester.pumpAndSettle();
    expect(find.text('Rot Luffy'), findsOneWidget);
  });

  testWidgets('ohne Daten: Hinweis statt leerer Seite, die Quellen bleiben waehlbar', (tester) async {
    await aufbauen(tester, leer: true);
    expect(find.text('Von Limitless sind noch keine Daten geladen.'), findsOneWidget);
    expect(find.text('Quelle: Limitless'), findsOneWidget);
    await tester.tap(find.text('Quelle: Limitless'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EGMAN · Turniere'));
    await tester.pumpAndSettle();
    expect(geoeffnet.single, startsWith('https://deckbuilder.egmanevents.com/optcg/tournaments'));
  });

  testWidgets('grosse Schrift laeuft in keiner Ansicht und keinem Blatt ueber', (tester) async {
    await aufbauen(tester, schrift: 1.4, besitz: {'OP18-001': 1});
    for (final ansicht in ['Decks', 'Turniere', 'Tierlist']) {
      await tippe(tester, find.descendant(of: find.byType(SegmentedButton<MetaAnsicht>), matching: find.text(ansicht)));
      expect(tester.takeException(), isNull, reason: ansicht);
    }
    await tippe(tester, find.text('Luffy').first);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    await tippe(tester, find.byTooltip('Farbe und eigene Karten'));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Anwenden'));
    await tester.pumpAndSettle();
    await tippe(tester, find.byTooltip('Wie die Rangliste entsteht'));
    expect(tester.takeException(), isNull);
  });
}
