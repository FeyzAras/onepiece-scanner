import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/anzahl_regler.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/my_decks.dart';
import 'package:onepiece_scanner/my_decks_view.dart';
import 'package:onepiece_scanner/spiel_deck_editor.dart';
import 'package:onepiece_scanner/spiel_deck_teile.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Karten zwischen Decks kopieren und verschieben, Decks duplizieren - in beiden Editoren, auf 360 dp
/// und mit 130 % Schrift. Ein Text, der nicht passt, laesst den Test scheitern.
void main() {
  setUpAll(echteSchriftLaden);
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  OpCard karte(String id, String name, String farbe, {String typ = 'CHARACTER'}) => OpCard(
      id: id, baseId: id, alt: false, name: name, rarity: 'R', cardType: typ, colors: [farbe], costLife: 4, effect: '');

  final matcher = CardMatcher([
    karte('OP01-001', 'Roronoa Zoro', 'Red', typ: 'LEADER'),
    karte('OP01-060', 'Donquixote Doflamingo', 'Blue', typ: 'LEADER'),
    karte('OP01-013', 'Sanji', 'Red'),
    karte('OP01-016', 'Nami', 'Red'),
    karte('OP01-077', 'Perona', 'Blue'),
  ]);

  late MeineDecks decks;
  setUp(() => decks = MeineDecks());

  Future<void> zeige(WidgetTester tester, Widget seite) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Mit einer Seite darunter, damit "Zurück" etwas zu schliessen hat
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => seite)),
          child: const Text('los'),
        ),
      ),
    ));
    await tester.tap(find.text('los'));
    await tester.pumpAndSettle();
  }

  Widget onePiece(String id) => DeckEditorSeite(
        umgebung: DeckUmgebung(
            decks: decks, matcher: matcher, besitzZurNummer: (_) => 0, aufWunschliste: (_) {}),
        deckId: id,
      );
  Widget magic(String id) => SpielDeckEditor(
        umgebung: SpielDeckUmgebung(
          katalog: musterKatalog('mtg'),
          decks: decks,
          besitz: (_) => 0,
          besitzStand: 0,
          preisVon: (_) => 0,
          aufWunschliste: (_) {},
          onAktualisieren: () {},
        ),
        deckId: id,
      );

  Future<void> tippe(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder zeile(String id) => find.byKey(ValueKey('deckkarte-$id'));

  /// Die Kartenliste steht unter Statistik und Sammlung - erst dorthin blaettern.
  Future<void> markiere(WidgetTester tester, String id) async {
    await tester.scrollUntilVisible(zeile(id), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(zeile(id));
    await tester.pumpAndSettle();
    await tester.longPress(zeile(id));
    await tester.pumpAndSettle();
  }

  testWidgets('One Piece: zwei Karten kopieren, unpassende genannt, Menge waehlbar, rueckgaengig', (tester) async {
    final rot = decks.anlegen(name: 'Rot', leaderId: 'OP01-001', karten: {'OP01-013': 4, 'OP01-016': 1, 'OP01-077': 1});
    final blau = decks.anlegen(name: 'Blau', leaderId: 'OP01-060', karten: {'OP01-077': 2});
    await zeige(tester, onePiece(rot));

    await markiere(tester, 'OP01-013');
    expect(find.text('1 ausgewählt'), findsOneWidget);
    await tippe(tester, find.text('Alle'));
    expect(find.text('3 ausgewählt'), findsOneWidget);
    await tippe(tester, find.text('Kopieren'));
    expect(find.text('Wohin kopieren?'), findsOneWidget);
    expect(find.text('Rot'), findsNothing, reason: 'das eigene Deck steht nicht zur Wahl');
    expect(find.text('2/50 Karten · 2 davon passen nicht'), findsOneWidget);
    await tippe(tester, find.byKey(ValueKey('zieldeck-$blau')));

    expect(find.text('Nach „Blau"'), findsOneWidget);
    expect(find.text('passt nicht in dieses Deck'), findsNWidgets(2));
    // Sanji: nur zwei der vier. Nami passt nicht und laesst sich abwaehlen, obwohl sie nur einmal da ist
    final regler = find.byType(AnzahlRegler);
    expect(regler, findsNWidgets(2));
    Finder minus(int i) => find.descendant(of: regler.at(i), matching: find.byType(IconButton)).first;
    await tippe(tester, minus(0));
    await tippe(tester, minus(0));
    await tippe(tester, minus(1));
    await tippe(tester, find.text('3 Karten kopieren'));

    expect(decks.deck(rot)!.karten, {'OP01-013': 4, 'OP01-016': 1, 'OP01-077': 1}, reason: 'hier bleibt alles');
    expect(decks.deck(blau)!.karten, {'OP01-077': 3, 'OP01-013': 2});
    expect(find.text('3 Karten nach „Blau" kopiert'), findsOneWidget);
    expect(find.text('Kopieren'), findsNothing, reason: 'die Auswahl ist beendet');
    await tippe(tester, find.text('Rückgängig'));
    expect(decks.deck(blau)!.karten, {'OP01-077': 2});
    expect(tester.takeException(), isNull);
  });

  testWidgets('eine einzelne passende Karte verschieben: ohne Rueckfrage', (tester) async {
    final a = decks.anlegen(name: 'A', leaderId: 'OP01-001', karten: {'OP01-013': 4, 'OP01-016': 1});
    final b = decks.anlegen(name: 'B');
    await zeige(tester, onePiece(a));
    await markiere(tester, 'OP01-016');
    await tippe(tester, find.text('Verschieben'));
    await tippe(tester, find.byKey(ValueKey('zieldeck-$b')));
    expect(find.text('1× Nami nach „B" verschoben'), findsOneWidget);
    expect(decks.deck(a)!.karten, {'OP01-013': 4});
    expect(decks.deck(b)!.karten, {'OP01-016': 1});
    await tippe(tester, find.text('Rückgängig'));
    expect(decks.deck(a)!.karten, {'OP01-013': 4, 'OP01-016': 1});
    expect(decks.deck(b)!.karten, isEmpty);
  });

  testWidgets('Magic: in ein neues Deck verschieben, es uebernimmt Commander und Format', (tester) async {
    final a = decks.anlegen(
        name: 'Goblins',
        leaderId: 'CMM-236',
        format: 'commander',
        karten: {'CMM-396': 1, 'LEA-295': 30, 'CMM-400': 1, 'ALT-1': 2});
    await zeige(tester, magic(a));
    expect(tester.takeException(), isNull);

    // Auch eine Karte, die der Katalog nicht kennt, laesst sich mitnehmen
    await markiere(tester, 'LEA-295');
    await tester.scrollUntilVisible(zeile('ALT-1'), 200, scrollable: find.byType(Scrollable).first);
    await tippe(tester, zeile('ALT-1'));
    expect(find.text('2 ausgewählt'), findsOneWidget);
    await tippe(tester, find.text('Verschieben'));
    await tippe(tester, find.text('In ein neues Deck'));
    expect(find.text('Sie verlassen dieses Deck.'), findsOneWidget);
    await tippe(tester, find.text('32 Karten verschieben'));

    // Wer jetzt abbricht, behaelt kein leeres Deck zurueck
    await tippe(tester, find.text('Abbrechen'));
    expect(decks.decks, hasLength(1));
    expect(find.text('2 ausgewählt'), findsOneWidget, reason: 'die Auswahl bleibt stehen');

    await tippe(tester, find.text('Verschieben'));
    await tippe(tester, find.text('In ein neues Deck'));
    await tippe(tester, find.text('32 Karten verschieben'));
    await tester.enterText(find.byType(TextField), 'Länder');
    await tester.pumpAndSettle();
    await tippe(tester, find.text('Anlegen'));
    final neu = decks.decks.firstWhere((d) => d.id != a);
    expect((neu.name, neu.leaderId, neu.format), ('Länder', 'CMM-236', 'commander'));
    expect(neu.karten, {'LEA-295': 30, 'ALT-1': 2});
    expect(decks.deck(a)!.karten, {'CMM-396': 1, 'CMM-400': 1});
    await tippe(tester, find.text('Rückgängig'));
    expect(decks.decks.single.karten, {'CMM-396': 1, 'CMM-400': 1, 'LEA-295': 30, 'ALT-1': 2},
        reason: 'das eigens angelegte Deck ist wieder weg');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Magic: das Ziel nennt Format und Stand, und was nicht hineingehoert', (tester) async {
    final modern = decks.anlegen(name: 'Blitz', format: 'modern', karten: {'LEA-161': 4, 'CMM-400': 1});
    decks.anlegen(name: 'Krenko', leaderId: 'CMM-236', format: 'commander', karten: {'CMM-396': 1});
    await zeige(tester, magic(modern));
    await markiere(tester, 'CMM-400');
    await tippe(tester, find.text('Kopieren'));
    expect(find.text('Commander · 2/100 Karten · 1 davon passt nicht'), findsOneWidget,
        reason: 'Counterspell ist blau, Krenko rot');
    expect(tester.takeException(), isNull);
  });

  for (final (name, editor, karten) in [
    ('One Piece', onePiece, {'OP01-013': 2}),
    ('Magic', magic, {'LEA-161': 2}),
  ]) {
    testWidgets('$name: duplizieren oeffnet die Kopie, das Original bleibt', (tester) async {
      final a = decks.anlegen(name: 'Mein Deck', karten: karten);
      await zeige(tester, editor(a));
      await tippe(tester, find.byType(PopupMenuButton<String>));
      await tippe(tester, find.text('Deck duplizieren'));
      expect(find.text('Mein Deck (Kopie)'), findsOneWidget);
      expect(find.textContaining('Kopie angelegt'), findsOneWidget);
      expect(decks.decks.map((d) => d.name), ['Mein Deck (Kopie)', 'Mein Deck']);
      decks.setzeKarte(decks.decks.first.id, karten.keys.first, 0);
      await tester.pumpAndSettle();
      expect(decks.deck(a)!.karten, karten);
      // Zurueck fuehrt zur Liste, nicht zum Original
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('los'), findsOneWidget);
    });

    testWidgets('$name: Zurueck beendet erst die Auswahl, dann den Editor', (tester) async {
      final a = decks.anlegen(name: 'Mein Deck', karten: karten);
      await zeige(tester, editor(a));
      await markiere(tester, karten.keys.first);
      await tippe(tester, zeile(karten.keys.first));
      expect(find.text('Karten antippen'), findsOneWidget);
      final knopf = find.ancestor(of: find.text('Verschieben'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      expect(tester.widget<ButtonStyleButton>(knopf).onPressed, isNull, reason: 'nichts markiert');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Karten antippen'), findsNothing);
      expect(find.text('Mein Deck'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('los'), findsOneWidget);
    });
  }
}
