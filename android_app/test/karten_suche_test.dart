import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/karten_suche.dart';

OpCard karte(String id, String name, {String rarity = 'R', String? produkt, String cardType = 'CHARACTER'}) => OpCard(
      id: id,
      baseId: id.replaceAll(RegExp(r'-ALT\d*$'), ''),
      alt: id.contains('-ALT'),
      name: name,
      rarity: rarity,
      cardType: cardType,
      effect: '',
      produkt: produkt,
    );

void main() {
  final katalog = [
    karte('OP17-040', 'Edward.Newgate', produkt: "The World’s Strongest Warriors"),
    karte('OP17-040-ALT', 'Edward.Newgate', rarity: 'TR', produkt: "The World’s Strongest Warriors"),
    karte('OP17-040-ALT2', 'Edward.Newgate', rarity: 'SP CARD', produkt: 'The Dominance of God'),
    karte('OP02-004', 'Edward.Newgate', rarity: 'L', cardType: 'LEADER', produkt: 'Paramount War'),
    karte('OP01-025', 'Roronoa Zoro', rarity: 'SR', produkt: 'Romance Dawn'),
    karte('OP01-001', 'Roronoa Zoro', rarity: 'L', cardType: 'LEADER', produkt: 'Romance Dawn'),
    karte('ST01-013', 'Roronoa Zoro', produkt: 'Straw Hat Crew'),
    karte('OP05-119', 'Monkey.D.Luffy', rarity: 'SEC'),
  ];
  List<String> ids(String anfrage) => KartenSuche.suchen(katalog, anfrage).map((k) => k.id).toList();

  group('Suchen', () {
    test('Name ohne Punkt und in Kleinbuchstaben', () {
      expect(ids('edward newgate'), hasLength(4));
      expect(ids('Newgate'), hasLength(4));
      expect(ids('monkey d luffy'), ['OP05-119']);
    });

    test('Nummer mit und ohne Strich - alle Motive, Normalversion zuerst', () {
      expect(ids('OP17-040'), ['OP17-040', 'OP17-040-ALT', 'OP17-040-ALT2']);
      expect(ids('op17040'), ['OP17-040', 'OP17-040-ALT', 'OP17-040-ALT2']);
    });

    test('mehrere Woerter grenzen ein', () {
      expect(ids('newgate sp'), ['OP17-040-ALT2']);
      expect(ids('zoro op01'), ['OP01-001', 'OP01-025']);
      expect(ids('zoro leader'), ['OP01-001']);
      expect(ids('newgate parallele'), ['OP17-040-ALT', 'OP17-040-ALT2']);
      expect(ids('newgate dominance'), ['OP17-040-ALT2']);
    });

    test('Name beginnt mit der Anfrage kommt vor "enthaelt"', () {
      final zwei = [karte('A-001', 'Sanji'), karte('A-002', 'Vinsmoke Sanji')];
      expect(KartenSuche.suchen(zwei, 'sanji').map((k) => k.id), ['A-001', 'A-002']);
      expect(KartenSuche.suchen(zwei.reversed.toList(), 'sanji').map((k) => k.id), ['A-001', 'A-002']);
    });

    test('nichts oder Leeres', () {
      expect(ids(''), isEmpty);
      expect(ids('   '), isEmpty);
      expect(ids('gibtsnicht'), isEmpty);
      expect(KartenSuche.passt(katalog.first, ''), isTrue, reason: 'leerer Filter laesst alles durch');
    });

    test('Begrenzung der Trefferzahl', () {
      final viele = [for (var i = 1; i <= 300; i++) karte('ZZ01-${'$i'.padLeft(3, '0')}', 'Pirat')];
      expect(KartenSuche.suchen(viele, 'pirat'), hasLength(150));
      expect(KartenSuche.suchen(viele, 'pirat', max: 10), hasLength(10));
    });

    test('im echten Katalog: das SP-Motiv von OP17-040 ist auffindbar', () {
      final datei = File('assets/cards.json');
      if (!datei.existsSync()) return;
      final echt = (jsonDecode(datei.readAsStringSync()) as List).cast<Map<String, dynamic>>().map(OpCard.fromJson).toList();
      final treffer = KartenSuche.suchen(echt, 'newgate sp');
      expect(treffer.map((k) => k.id), contains('OP17-040-ALT2'));
      expect(KartenSuche.suchen(echt, 'OP18-001').first.id, 'OP18-001', reason: 'OP18 ist im Katalog');
    });
  });

  group('Seite "Karte hinzufügen"', () {
    testWidgets('suchen, Anzahl und Ordner waehlen, hinzufuegen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final aufgenommen = <(String, int, String)>[];

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => KarteHinzufuegenSeite.oeffnen(
                  context,
                  katalog: katalog,
                  ordner: const [
                    ScanFolder(id: 'default', name: 'Meine Sammlung'),
                    ScanFolder(id: 'tausch', name: 'Tauschkarten'),
                  ],
                  aktiverOrdner: 'default',
                  preisVon: (k) => k.id == 'OP17-040-ALT2' ? 74.46 : 0.16,
                  onHinzufuegen: (k, n, o) => aufgenommen.add((k.id, n, o)),
                ),
                child: const Text('los'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('los'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Suche nach Name'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'newgate sp');
      await tester.pumpAndSettle();
      expect(find.text('1 Treffer'), findsOneWidget);
      expect(find.text('74,46 €'), findsOneWidget);

      await tester.tap(find.text('Edward.Newgate'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_circle_outline).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meine Sammlung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tauschkarten').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('2× hinzufügen'));
      await tester.pumpAndSettle();

      expect(aufgenommen, [('OP17-040-ALT2', 2, 'tausch')]);
      // Die Seite bleibt offen fuer die naechste Karte
      expect(find.text('Karte hinzufügen'), findsOneWidget);

      // Grosse Mengen tippt man ein - leer oder 0 geht nicht
      await tester.tap(find.text('Edward.Newgate'));
      await tester.pumpAndSettle();
      final feld = find.byType(TextField).last;
      await tester.enterText(feld, '');
      await tester.pumpAndSettle();
      final knopf = find.widgetWithText(FilledButton, 'Hinzufügen');
      expect(tester.widget<FilledButton>(knopf).onPressed, isNull);
      await tester.enterText(feld, '0');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(knopf).onPressed, isNull);
      await tester.enterText(feld, '1250');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.remove_circle_outline).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1.249× hinzufügen'));
      await tester.pumpAndSettle();
      expect(aufgenommen.last, ('OP17-040-ALT2', 1249, 'tausch'), reason: 'der zuletzt gewaehlte Ordner bleibt vorgewaehlt');
    });
  });
}
