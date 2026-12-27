import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/my_decks.dart';
import 'package:onepiece_scanner/my_decks_view.dart';
import 'package:onepiece_scanner/spiel_deck_editor.dart';
import 'package:onepiece_scanner/spiel_deck_teile.dart';
import 'package:onepiece_scanner/spiel_meta.dart';
import 'package:onepiece_scanner/spielprotokoll.dart';
import 'package:onepiece_scanner/spielprotokoll_view.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Eigene Partien: Aus wenigen Eintraegen wird eine Siegquote, nach der jemand sein Deck umbaut.
/// Sie muss stimmen, und kein Eintrag darf verloren gehen.
void main() {
  Partie partie(int tag, Ergebnis e, [List<String> gegner = const [], String notiz = '']) =>
      Partie(am: DateTime(2026, 12, tag, 20, 15), gegner: gegner, ergebnis: e, notiz: notiz);

  MeinDeck deck(String id, [List<Partie> partien = const []]) =>
      MeinDeck(id: id, name: 'Deck $id', geaendert: DateTime(2026), partien: partien);

  const s = Ergebnis.sieg, n = Ergebnis.niederlage, u = Ergebnis.unentschieden;

  group('Rechnung', () {
    test('Unentschieden zaehlen als Partie, aber nicht fuer die Quote', () {
      final b = Bilanz.von([partie(1, s), partie(2, s), partie(3, n), partie(4, u)]);
      expect(b.partien, 4);
      expect(b.quote, closeTo(2 / 3, 1e-9));
      expect(b.text, '2 Siege · 1 Niederlage · 1 Unentschieden');
      expect(Bilanz.von([partie(1, s)]).text, '1 Sieg · 0 Niederlagen');
    });

    test('ohne entschiedene Partie gibt es keine Quote statt 0 %', () {
      expect(const Bilanz().quote, isNull);
      expect(Bilanz.von([partie(1, u)]).quote, isNull);
    });

    test('je Gegner: Schreibweise egal, die letzte wird gezeigt, meistgespielte zuerst', () {
      final g = bilanzJeGegner([
        partie(1, s, ['zoro']),
        partie(5, n, ['Zoro']),
        partie(3, s, ['Nami']),
        partie(4, s),
      ]);
      expect(g.map((x) => (x.name, x.bilanz.partien)), [('Zoro', 2), ('Nami', 1)]);
      expect(g.first.bilanz.quote, 0.5);
    });

    test('Commander-Runde: zaehlt fuer jeden Gegner, derselbe Name aber nur einmal', () {
      final g = bilanzJeGegner([partie(1, s, ['Krenko, Mob Boss', 'Tymna the Weaver', 'Krenko, Mob Boss'])]);
      expect(g.map((x) => (x.name, x.bilanz.partien)), [('Krenko, Mob Boss', 1), ('Tymna the Weaver', 1)]);
    });

    test('Namen ohne lateinische Buchstaben fallen nicht zusammen', () {
      expect(bilanzJeGegner([partie(1, s, ['ゾロ']), partie(2, s, ['ナミ'])]), hasLength(2));
    });
  });

  group('Vorschlaege', () {
    final frueher = [partie(1, s, ['Nami']), partie(2, s, ['Zoro Rush']), partie(3, n, ['Zoro Rush'])];

    test('eigene Gegner zuerst, haeufigste oben, ohne Doppelte', () {
      expect(gegnerVorschlaege(text: '', frueher: frueher, weitere: ['Lucy', 'nami']), ['Zoro Rush', 'Nami', 'Lucy']);
    });

    test('getippter Text filtert, was dasteht wird nicht noch einmal vorgeschlagen', () {
      expect(gegnerVorschlaege(text: 'zo', frueher: frueher, weitere: const []), ['Zoro Rush']);
      expect(gegnerVorschlaege(text: 'Zoro Rush', frueher: frueher, weitere: const []), isEmpty);
      expect(gegnerVorschlaege(text: '', frueher: frueher, weitere: const [], ohne: ['NAMI']), ['Zoro Rush']);
    });

    test('hoechstens sechs, und mehr wird gar nicht erst gesucht', () {
      var geholt = 0;
      Iterable<String> viele() sync* {
        for (var i = 0; i < 1000; i++) {
          geholt++;
          yield 'Deck $i';
        }
      }

      expect(gegnerVorschlaege(text: '', frueher: const [], weitere: viele()), hasLength(6));
      expect(geholt, lessThan(10));
    });

    test('One Piece: Leader mit Nummer, neueste Booster zuerst, keine Alt-Arts', () {
      OpCard karte(String id, String name, {String typ = 'LEADER'}) => OpCard(
          id: id, baseId: id.replaceAll('-ALT', ''), alt: id.endsWith('-ALT'), name: name, rarity: 'L', cardType: typ, effect: '');
      final umgebung = DeckUmgebung(
        decks: MeineDecks(),
        matcher: CardMatcher([
          karte('OP01-001', 'Roronoa Zoro'),
          karte('ST20-001', 'Roronoa Zoro'),
          karte('OP12-020', 'Roronoa Zoro'),
          karte('OP12-020-ALT', 'Roronoa Zoro'),
          karte('OP01-025', 'Roronoa Zoro', typ: 'CHARACTER'),
          karte('OP01-016', 'Nami'),
        ]),
        besitzZurNummer: (_) => 0,
        aufWunschliste: (_) {},
      );
      expect(umgebung.leaderZumText('zoro'),
          ['Roronoa Zoro (OP12-020)', 'Roronoa Zoro (OP01-001)', 'Roronoa Zoro (ST20-001)']);
      expect(umgebung.leaderZumText('op01-001'), ['Roronoa Zoro (OP01-001)']);
      expect(umgebung.leaderZumText(' '), isEmpty);
    });

    ProtokollUmgebung fuer(String spiel, {String? format}) {
      final decks = MeineDecks();
      final id = decks.anlegen(name: 'Test', format: format);
      return protokollVon(
        SpielDeckUmgebung(
          katalog: musterKatalog(spiel),
          decks: decks,
          besitz: (_) => 0,
          besitzStand: 0,
          preisVon: (_) => 0,
          aufWunschliste: (_) {},
          meta: SpielMeta.parse(jsonEncode(musterMeta(spiel))),
          onAktualisieren: () {},
        ),
        id,
      );
    }

    test('Magic Commander: erst die Rangliste, dann jeder Commander; mehrere Gegner', () {
      final c = fuer('mtg', format: 'commander');
      expect(c.mehrere, isTrue);
      expect(c.suche('').first, 'Tymna the Weaver');
      expect(c.suche('krenko'), contains('Krenko, Mob Boss'));
      expect(c.suche('lightning'), isEmpty, reason: 'kein Commander');
    });

    test('Magic Modern: Decks aus der Rangliste dieses Formats, ein Gegner', () {
      final m = fuer('mtg', format: 'modern');
      expect(m.mehrere, isFalse);
      expect(m.suche('').toSet(), {'Red Deck Wins', 'Counterspell Control'});
      expect(m.suche('red'), ['Red Deck Wins']);
    });

    test('Fusion World: Leader mit Nummer; ohne Rangliste und ohne Text nichts', () {
      final f = fuer('fw');
      expect(f.suche('goku'), ['Son Goku (FB01-001)']);
      expect(f.suche('vegeta'), isEmpty, reason: 'nur als Battle-Karte im Muster');
      expect(f.suche(''), isEmpty);
    });
  });

  group('Speichern', () {
    test('eintragen, aendern, loeschen - jede Aenderung wird gespeichert', () {
      var gespeichert = 0;
      final m = MeineDecks(onAenderung: () => gespeichert++)..laden([deck('a'), deck('b')]);
      m.partieSpeichern('a', partie(3, s));
      m.partieSpeichern('a', partie(5, n));
      m.partieSpeichern('a', partie(4, u));
      expect(m.deck('a')!.partien.map((p) => p.am.day), [5, 4, 3], reason: 'neueste zuerst');
      m.partieSpeichern('a', partie(4, s, ['Nami']));
      expect(m.deck('a')!.partien.map((p) => p.ergebnis), [n, s, s], reason: 'ersetzt, nicht verdoppelt');
      m.partieLoeschen('a', partie(5, n).am);
      expect(m.deck('a')!.partien, hasLength(2));
      expect(m.deck('b')!.partien, isEmpty);
      expect(gespeichert, 5);
      m.partieLoeschen('a', DateTime(2020));
      m.partieSpeichern('fehlt', partie(1, s));
      expect(gespeichert, 5);
    });

    test('Umbenennen und Karten aendern laesst das Protokoll stehen', () {
      final m = MeineDecks()..laden([deck('a', [partie(1, s)])]);
      m.setzeKarte('a', 'OP01-013', 4);
      m.ersetzen(m.deck('a')!.kopieMit(name: 'Neu'));
      expect(m.deck('a')!.partien, hasLength(1));
    });

    test('Rundlauf ueber den Datensatz der Sammlung, also auch ueber die Sicherung', () {
      final roh = CollectionStore.encode(CollectionState(
        folders: const [],
        activeFolderId: 'default',
        scans: const [],
        myDecks: [deck('a', [partie(2, n, ['Krenko, Mob Boss', 'Nami'], 'zu langsam'), partie(1, s)])],
      ));
      final p = CollectionStore.parse(roh)!.myDecks.single.partien;
      expect(p.map((x) => (x.am, x.ergebnis, x.notiz)),
          [(partie(2, n).am, n, 'zu langsam'), (partie(1, s).am, s, '')]);
      expect(p.first.gegner, ['Krenko, Mob Boss', 'Nami'], reason: 'das Komma trennt keine Gegner');
    });

    test('eine eben eingetragene Partie ist nach dem Laden dieselbe', () {
      final p = Partie(am: Partie.jetzt(), ergebnis: s);
      expect(Partie.fromJson(jsonDecode(jsonEncode(p.toJson())))!.am, p.am);
    });

    test('Decks ohne Partien bleiben im Datensatz wie vorher', () {
      expect(deck('a').toJson().containsKey('partien'), isFalse);
      expect(MeinDeck.fromJson({'id': 'a', 'name': 'Alt'})!.partien, isEmpty);
    });

    test('kaputte Partien fallen einzeln weg, das Deck bleibt', () {
      final d = MeinDeck.fromJson({
        'id': 'a',
        'name': 'Gut',
        'partien': [
          'x',
          {'e': 's'},
          {'at': 5, 'e': 'gewonnen'},
          {'at': 5, 'e': 's', 'g': ['Nami', 7, '  '], 't': 3},
        ],
      })!;
      expect(d.partien.single.gegner, ['Nami']);
      expect(d.partien.single.notiz, '');
      expect(MeinDeck.fromJson({'id': 'a', 'name': 'Gut', 'partien': 'x'})!.partien, isEmpty);
    });
  });

  group('Anzeige', () {
    setUpAll(echteSchriftLaden);
    setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
    tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

    late MeineDecks decks;

    Future<void> aufbauen(
      WidgetTester tester,
      List<Partie> partien, {
      bool mehrere = false,
      List<String> weitere = const ['Lucy', 'Nami'],
      double schrift = 1.3,
    }) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = schrift;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      decks = MeineDecks()..laden([deck('a', partien)]);
      final umgebung = ProtokollUmgebung(
        decks: decks,
        deckId: 'a',
        suche: (t) => weitere.where((w) => w.toLowerCase().contains(t.toLowerCase())),
        mehrere: mehrere,
        beispiel: 'z. B. Zoro',
      );
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(
          body: ListenableBuilder(listenable: decks, builder: (_, _) => ProtokollKasten(umgebung: umgebung)),
        ),
      ));
    }

    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final speichern = find.widgetWithText(FilledButton, 'Speichern');
    List<Partie> partien() => decks.deck('a')!.partien;

    testWidgets('erste Partie: Ergebnis ist Pflicht, Gegner per Vorschlag', (tester) async {
      await aufbauen(tester, const []);
      expect(find.text('Alle ansehen'), findsNothing);
      await tippe(tester, find.text('Partie eintragen'));
      expect(tester.widget<FilledButton>(speichern).onPressed, isNull);
      expect(find.text('Weiterer Gegner'), findsNothing);
      await tippe(tester, find.text('Gewonnen'));
      await tippe(tester, find.text('Lucy'));
      await tester.enterText(find.byKey(const ValueKey('notiz')), ' gute Starthand ');
      await tippe(tester, speichern);
      expect(partien().single.gegner, ['Lucy']);
      expect((partien().single.ergebnis, partien().single.notiz), (s, 'gute Starthand'));
      expect(find.text('100 %'), findsOneWidget);
      expect(find.text('gewonnen\n1 Sieg · 0 Niederlagen'), findsOneWidget);
    });

    testWidgets('Abbrechen traegt nichts ein', (tester) async {
      await aufbauen(tester, const []);
      await tippe(tester, find.text('Partie eintragen'));
      await tippe(tester, find.text('Verloren'));
      await tippe(tester, find.text('Abbrechen'));
      expect(partien(), isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('Commander: mehrere Gegner, Vorschlaege gelten fuer das neue Feld', (tester) async {
      await aufbauen(tester, const [], mehrere: true);
      await tippe(tester, find.text('Partie eintragen'));
      expect(find.text('Weiterer Gegner'), findsNothing, reason: 'erst, wenn der erste dasteht');
      await tippe(tester, find.text('Verloren'));
      await tippe(tester, find.text('Lucy'));
      await tippe(tester, find.text('Weiterer Gegner'));
      expect(find.widgetWithText(ActionChip, 'Lucy'), findsNothing, reason: 'steht schon da');
      await tippe(tester, find.widgetWithText(ActionChip, 'Nami'));
      await tippe(tester, find.text('Weiterer Gegner'));
      await tippe(tester, speichern);
      expect(partien().single.gegner, ['Lucy', 'Nami'], reason: 'das leere dritte Feld zaehlt nicht');
    });

    testWidgets('alle ansehen, aendern, loeschen, rueckgaengig', (tester) async {
      await aufbauen(tester, [partie(9, u, ['Nami']), partie(8, n, ['Zoro'], 'Mulligan'), partie(7, s, ['Zoro'])]);
      expect(find.text('50 %'), findsOneWidget);
      await tippe(tester, find.text('Alle ansehen'));
      expect(tester.takeException(), isNull);
      expect(find.text('Unentschieden zählen nicht für die Siegquote.'), findsOneWidget);
      expect(find.text('Verloren gegen Zoro'), findsOneWidget);
      expect(find.text('08.12.2026, 20:15'), findsOneWidget);

      await tippe(tester, find.text('Verloren gegen Zoro'));
      expect(find.text('Partie ändern'), findsOneWidget);
      await tippe(tester, find.text('Gewonnen'));
      await tippe(tester, speichern);
      expect(partien().map((p) => p.ergebnis), [u, s, s]);
      expect(partien()[1].notiz, 'Mulligan', reason: 'was nicht angefasst wurde, bleibt');

      await tippe(tester, find.text('Unentschieden gegen Nami'));
      await tippe(tester, find.text('Löschen'));
      expect(partien(), hasLength(2));
      await tippe(tester, find.text('Rückgängig'));
      expect(partien().map((p) => p.am.day), [9, 8, 7]);
    });

    testWidgets('viele Gegner: erst acht, dann alle', (tester) async {
      await aufbauen(tester, [
        for (var i = 1; i <= 12; i++) partie(i, s, ['Ein ziemlich langer Name eines Decks, das kein Ende nimmt $i']),
      ]);
      await tippe(tester, find.text('Alle ansehen'));
      expect(tester.takeException(), isNull);
      expect(find.text('1 Sieg · 0 Niederlagen'), findsNWidgets(8));
      await tippe(tester, find.text('Alle 12 Gegner zeigen'));
      expect(tester.takeException(), isNull);
      expect(find.text('1 Sieg · 0 Niederlagen'), findsNWidgets(12));
      expect(find.text('Alle 12 Gegner zeigen'), findsNothing);
    });

    testWidgets('mit offener Tastatur bleibt Speichern erreichbar', (tester) async {
      await aufbauen(tester, const [], mehrere: true);
      await tippe(tester, find.text('Partie eintragen'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tippe(tester, find.text('Gewonnen'));
      await tippe(tester, speichern);
      expect(partien(), hasLength(1));
    });

    test('Kurzfassung fuer die Deckliste und Satz im Loeschdialog', () {
      expect(protokollKurz(deck('a')), isNull);
      expect(protokollKurz(deck('a', [partie(1, s), partie(2, s), partie(3, n)])), '3 Partien · 67 % gewonnen');
      expect(protokollKurz(deck('a', [partie(1, u)])), '1 Partie');
      expect(protokollGehtMit(deck('a')), '');
      expect(protokollGehtMit(deck('a', [partie(1, u)])), contains('mit 1 Partie geht weg'));
    });
  });
}
