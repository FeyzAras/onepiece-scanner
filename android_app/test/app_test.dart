import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/anzahl_regler.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/main.dart';
import 'package:onepiece_scanner/meta_view.dart';
import 'package:onepiece_scanner/scanner_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Die ganze App mit echtem Katalog: was in home_page.dart zusammenlaeuft - entfernen, rueckgaengig,
/// scannen mit Plus, Ordner loeschen und zurueckholen. Geprueft wird auch der gespeicherte Stand.
void main() {
  int ms(int tag) => DateTime(2026, 12, tag).millisecondsSinceEpoch;
  Map<String, dynamic> scan(String id, String ordner, int tag) => {'id': id, 'folder': ordner, 'how': 'number', 'at': ms(tag)};

  // Ein Knopf, den etwas anderes verdeckt, ist ein Fehler und keine Warnung
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  Future<void> starten(WidgetTester tester, List<Map<String, dynamic>> scans, {Map<String, int> wunsch = const {}}) async {
    // Der Texterkenner des Scanners meldet sich beim Abbau an einem Kanal, den es hier nicht gibt
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('google_mlkit_text_recognizer'), (_) async => null);
    // Im Zwischenspeicher laegen sonst halb geladene Dateien des vorigen Tests - die werden nie fertig
    rootBundle.clear();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'collection_v2': jsonEncode({
        'v': 2,
        'folders': [
          {'id': 'default', 'name': 'Meine Sammlung'},
          {'id': 't', 'name': 'Tausch'},
        ],
        'active': 'default',
        'scans': scans,
        'wishlist': wunsch,
      }),
    });
    await tester.pumpWidget(const TcgScannerApp());
    await tester.pump(const Duration(milliseconds: 300));
    // Zuerst kommt die Auswahl des Kartenspiels
    await tester.tap(find.byKey(const ValueKey('spiel-op')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Katalog, Versionen und Decklisten kommen aus den echten Dateien - das braucht echte Zeit
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (tester.widget<ScannerView>(find.byType(ScannerView, skipOffstage: false)).matcher != null) break;
    }
  }

  Future<void> weiter(WidgetTester tester) async {
    // Kein pumpAndSettle: Der Ladekreis des Deck-Reiters dreht sich im Test endlos
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> tippe(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await weiter(tester);
  }

  Future<CollectionState> gespeichert(WidgetTester tester) async =>
      (await tester.runAsync(() => CollectionStore.load()))!;

  Future<void> abbauen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Finder reiter(String name) => find.descendant(of: find.byType(NavigationBar), matching: find.text(name));

  testWidgets('es geht mit der Sammlung los, die Kamera bleibt aus, bis man scannt', (tester) async {
    await starten(tester, [scan('OP01-016', 'default', 15)]);
    ScannerView scanner() => tester.widget<ScannerView>(find.byType(ScannerView, skipOffstage: false));
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(find.text('Nami'), findsOneWidget);
    expect(scanner().aktiv, isFalse);
    await tippe(tester, reiter('Scannen'));
    expect(scanner().aktiv, isTrue);
    await abbauen(tester);
  });

  testWidgets('verschieben: gespeichert, neuer Ordner, rueckgaengig', (tester) async {
    Map<String, dynamic> mit(Map<String, dynamic> s, Angaben a) => {...s, ...a.toJson()};
    const japanisch = Angaben(sprache: Sprache.ja, zustand: Zustand.nm, tausch: true);
    await starten(tester, [
      mit(scan('OP01-016', 'default', 20), japanisch),
      scan('OP01-025', 'default', 15),
      scan('OP01-016', 't', 10),
    ]);
    List<(String, String, String)> wo(CollectionState s) =>
        [for (final x in s.scans) (x.cardId, x.folderId, x.angaben.kurz)];
    final vorher = await gespeichert(tester);
    expect(wo(vorher).first, ('OP01-016', 'default', 'Japanisch · NM'));

    await tester.longPress(find.text('Nami'));
    await weiter(tester);
    await tippe(tester, find.text('Verschieben'));
    await tippe(tester, find.byKey(const ValueKey('ziel-t')));
    expect(find.text('Nami nach „Tausch" verschoben'), findsOneWidget);
    var stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-016', 't', 'Japanisch · NM'), ('OP01-025', 'default', ''), ('OP01-016', 't', '')]);
    expect(stand.scans.first.angaben, japanisch);
    expect(stand.scans.first.at, vorher.scans.first.at, reason: 'der Zeitpunkt bleibt');
    expect(stand.deleted, isEmpty);

    await tippe(tester, find.text('Rückgängig'));
    expect(wo(await gespeichert(tester)), wo(vorher), reason: 'nur die verschobene geht zurueck');

    // In einen neuen Ordner: Neue Scans landen weiter im bisherigen
    await tester.longPress(find.text('Nami'));
    await weiter(tester);
    await tippe(tester, find.text('Verschieben'));
    await tippe(tester, find.text('In einen neuen Ordner'));
    await tippe(tester, find.text('2 Karten verschieben'));
    await tester.enterText(find.byType(TextField).last, 'Binder');
    await tippe(tester, find.text('Anlegen'));
    expect(find.text('2× Nami nach „Binder" verschoben'), findsOneWidget);
    stand = await gespeichert(tester);
    expect(stand.folders.map((f) => f.name), ['Meine Sammlung', 'Tausch', 'Binder']);
    expect(stand.activeFolderId, 'default');
    final binder = stand.folders.last.id;
    expect(stand.scans.map((s) => s.folderId), [binder, 'default', binder]);
    await abbauen(tester);
  });

  testWidgets('kopieren: nur einmal gezaehlt oder als weitere Karte, je mit Rueckgaengig', (tester) async {
    const japanisch = Angaben(sprache: Sprache.ja, zustand: Zustand.nm, tausch: true);
    await starten(tester, [
      {...scan('OP01-016', 'default', 20), ...japanisch.toJson()},
      scan('OP01-025', 'default', 15),
    ], wunsch: {'OP01-016': 1});
    List<(String, String, bool)> wo(CollectionState s) =>
        [for (final x in s.scans) (x.cardId, x.ordner.join('+'), x.angaben.tausch)];
    Future<void> kopieren(String antwort) async {
      await tester.longPress(find.text('Nami'));
      await weiter(tester);
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.byKey(const ValueKey('ziel-t')));
      await tippe(tester, find.text(antwort));
    }

    await kopieren('Nur einmal zählen');
    expect(find.text('Nami steht jetzt auch in „Tausch"'), findsOneWidget);
    var stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-016', 'default+t', true), ('OP01-025', 'default', false)]);
    expect(stand.wishlist, {'OP01-016': 1}, reason: 'es ist keine neue Karte');
    expect(find.textContaining('2 Karten · 2 verschiedene', findRichText: true), findsOneWidget);
    await tippe(tester, find.text('Rückgängig'));
    expect(wo(await gespeichert(tester)), [('OP01-016', 'default', true), ('OP01-025', 'default', false)]);

    await kopieren('Als weitere Karte zählen');
    expect(find.text('Nami zusätzlich in „Tausch"'), findsOneWidget);
    stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-016', 't', false), ('OP01-016', 'default', true), ('OP01-025', 'default', false)]);
    expect(stand.scans.first.angaben, const Angaben(sprache: Sprache.ja, zustand: Zustand.nm));
    expect(stand.scans.first.how, 'manual');
    expect(stand.wishlist, isEmpty, reason: 'eine gesuchte Karte ist dazugekommen');
    await tippe(tester, find.text('Rückgängig'));
    stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-016', 'default', true), ('OP01-025', 'default', false)]);
    expect(stand.wishlist, {'OP01-016': 1});
    await abbauen(tester);
  });

  testWidgets('Karte in zwei Ordnern: herausnehmen, ganz entfernen, Ordner loeschen', (tester) async {
    await starten(tester, [
      {...scan('OP01-016', 'default', 20), 'auch': ['t']},
      scan('OP01-025', 't', 15),
    ]);
    List<(String, String)> wo(CollectionState s) => [for (final x in s.scans) (x.cardId, x.ordner.join('+'))];
    final vorher = wo(await gespeichert(tester));

    await tippe(tester, find.text('Nami'));
    await tester.ensureVisible(find.byKey(const ValueKey('heraus-default')));
    await weiter(tester);
    await tippe(tester, find.byKey(const ValueKey('heraus-default')));
    expect(find.text('Nami aus „Meine Sammlung" genommen'), findsOneWidget);
    var stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-016', 't'), ('OP01-025', 't')]);
    expect(stand.deleted, isEmpty, reason: 'sie ist noch da');
    await tippe(tester, find.text('Rückgängig'));
    expect(wo(await gespeichert(tester)), vorher);

    // Unter "Alle Ordner" geht sie ganz - und kommt in beide Ordner zurueck
    await tester.longPress(find.text('Nami'));
    await weiter(tester);
    await tippe(tester, find.text('1 Karte entfernen'));
    await tippe(tester, find.text('1 Karte entfernen').last);
    stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-025', 't')]);
    expect(stand.deleted.single.scan.ordner, ['default', 't']);
    await tippe(tester, find.text('Rückgängig'));
    stand = await gespeichert(tester);
    expect(wo(stand), vorher);
    expect(stand.deleted, isEmpty);

    // Ordner loeschen: Nami bleibt in der Sammlung, Zoro geht in den Verlauf
    final ordner = find.widgetWithText(ActionChip, 'Ordner');
    await tester.dragUntilVisible(
        ordner, find.ancestor(of: find.byType(FilterChip).first, matching: find.byType(ListView)).first, const Offset(-60, 0));
    await weiter(tester);
    await tippe(tester, ordner);
    expect(find.text('2 Karten'), findsOneWidget, reason: 'in „Tausch" stehen beide');
    await tippe(tester, find.descendant(of: find.widgetWithText(ListTile, 'Tausch'), matching: find.byIcon(Icons.delete_outline)));
    expect(find.textContaining('Eine Karte darin wird ebenfalls entfernt'), findsOneWidget);
    expect(find.textContaining('Eine Karte steht auch in einem anderen Ordner und bleibt dort'), findsOneWidget);
    await tippe(tester, find.text('Löschen'));
    stand = await gespeichert(tester);
    expect(wo(stand), [('OP01-016', 'default')]);
    expect(stand.deleted.map((g) => g.scan.cardId), ['OP01-025']);
    await abbauen(tester);
  });

  testWidgets('entfernen, rueckgaengig, spaeter zurueckholen', (tester) async {
    await starten(tester, [
      scan('OP01-025', 'default', 20),
      scan('OP01-016', 'default', 15),
      scan('OP01-016', 't', 10),
      scan('OP01-003', 'default', 5),
    ]);
    await tippe(tester, reiter('Sammlung'));
    await tester.longPress(find.text('Nami'));
    await weiter(tester);
    await tippe(tester, find.text('2 Karten entfernen'));
    await tippe(tester, find.text('2 Karten entfernen').last);
    expect(find.text('2× Nami entfernt'), findsOneWidget);
    var stand = await gespeichert(tester);
    expect(stand.scans.map((s) => s.cardId), ['OP01-025', 'OP01-003']);
    expect(stand.deleted.map((g) => (g.scan.cardId, g.ordnerName)), [('OP01-016', 'Meine Sammlung'), ('OP01-016', 'Tausch')]);

    await tippe(tester, find.text('Rückgängig'));
    stand = await gespeichert(tester);
    expect(stand.scans.map((s) => (s.cardId, s.folderId)),
        [('OP01-025', 'default'), ('OP01-016', 'default'), ('OP01-016', 't'), ('OP01-003', 'default')],
        reason: 'jede Karte an ihrem alten Platz und im alten Ordner');
    expect(stand.deleted, isEmpty);

    // Hinweis verschwindet von selbst; danach fuehrt der Weg ueber den Verlauf
    await tester.longPress(find.text('Nami'));
    await weiter(tester);
    await tippe(tester, find.text('2 Karten entfernen'));
    await tippe(tester, find.text('2 Karten entfernen').last);
    await tester.pump(const Duration(seconds: 7));
    await weiter(tester);
    expect(find.text('Rückgängig'), findsNothing);
    await tippe(tester, find.text('Gelöscht · 2'));
    await tippe(tester, find.text('Alle zurückholen'));
    stand = await gespeichert(tester);
    expect(stand.scans, hasLength(4));
    expect(stand.deleted, isEmpty);
    await abbauen(tester);
  });

  testWidgets('nach dem Scan: Plus legt nach, Minus nimmt zurueck', (tester) async {
    await starten(tester, [scan('OP01-025', 'default', 20)]);
    await tippe(tester, reiter('Scannen'));
    final scanner = tester.widget<ScannerView>(find.byType(ScannerView));
    final nami = scanner.matcher!.byId('OP01-016')!;
    expect(find.byType(ZuletztGescannt), findsNothing);

    scanner.onScanned(MatchResult(nami, true, [nami], ArtworkPick.single));
    await weiter(tester);
    expect(find.descendant(of: find.byType(ZuletztGescannt), matching: find.text('×1')), findsOneWidget);
    await tippe(tester, find.byTooltip('Noch eine gleiche Karte'));
    await tippe(tester, find.byTooltip('Noch eine gleiche Karte'));
    var stand = await gespeichert(tester);
    expect(stand.scans.map((s) => (s.cardId, s.how)),
        [('OP01-016', 'manual'), ('OP01-016', 'manual'), ('OP01-016', 'number+name'), ('OP01-025', 'number')]);

    await tippe(tester, find.byTooltip('Eine wieder entfernen'));
    expect(find.text('×2'), findsOneWidget);
    expect(find.textContaining('entfernt'), findsNothing, reason: 'solange noch eine da ist, reicht das Plus');
    await tippe(tester, find.byTooltip('Eine wieder entfernen'));
    await tippe(tester, find.descendant(of: find.byType(ZuletztGescannt), matching: find.byIcon(Icons.delete_outline)));
    expect(find.byType(ZuletztGescannt), findsNothing);
    expect(find.text('1× Nami entfernt'), findsOneWidget);
    stand = await gespeichert(tester);
    expect(stand.scans.map((s) => s.cardId), ['OP01-025']);
    expect(stand.deleted, hasLength(3));
    await abbauen(tester);
  });

  testWidgets('Sprache vorgeben, nach dem Scan aendern, anbieten, eintauschen, rueckgaengig', (tester) async {
    await starten(tester, [scan('OP01-025', 'default', 20)]);
    await tippe(tester, reiter('Scannen'));
    final scanner = tester.widget<ScannerView>(find.byType(ScannerView));
    scanner.onVorgabe!();
    await weiter(tester);
    await tippe(tester, find.text('Japanisch'));
    await tippe(tester, find.text('NM'));
    await tippe(tester, find.text('Übernehmen'));
    expect(tester.widget<ScannerView>(find.byType(ScannerView)).vorgabe.kurz, 'Japanisch · NM');

    final nami = scanner.matcher!.byId('OP01-016')!;
    scanner.onScanned(MatchResult(nami, true, [nami], ArtworkPick.single));
    await weiter(tester);
    await tippe(tester, find.byTooltip('Noch eine gleiche Karte'));
    // Aendern gilt fuer alle, die seit dem Scan dazukamen - und nicht fuer die Vorgabe
    await tippe(tester, find.byTooltip('Sprache und Zustand ändern'));
    await tippe(tester, find.text('EX'));
    await tippe(tester, find.text('Übernehmen'));
    var stand = await gespeichert(tester);
    expect(stand.scans.map((s) => s.angaben.kurz), ['Japanisch · EX', 'Japanisch · EX', '']);
    expect(await tester.runAsync(() => AngabenVorgabe.laden(scanner.spiel)),
        const Angaben(sprache: Sprache.ja, zustand: Zustand.nm));

    await tippe(tester, reiter('Sammlung'));
    await tester.longPress(find.text('Nami'));
    await weiter(tester);
    await tippe(tester, find.text('Zum Tauschen'));
    await tippe(tester, find.text('2 Karten anbieten'));
    await tippe(tester, find.text('Ansehen'));
    expect(find.text('2× Nami'), findsOneWidget);
    await tippe(tester, find.text('2× Nami'));
    await tippe(tester, find.byTooltip('Eine weniger'));
    await tippe(tester, find.text('Getauscht'));
    expect(find.text('Nami getauscht'), findsOneWidget);
    stand = await gespeichert(tester);
    expect(stand.scans, hasLength(2));
    expect(stand.deleted.single.scan.angaben, const Angaben(sprache: Sprache.ja, zustand: Zustand.ex, tausch: true));

    await tippe(tester, find.text('Rückgängig'));
    expect(find.text('2× Nami'), findsOneWidget, reason: 'die Tauschliste zieht mit');
    stand = await gespeichert(tester);
    expect(stand.scans.map((s) => (s.cardId, s.angaben.tausch)),
        [('OP01-016', true), ('OP01-016', true), ('OP01-025', false)]);
    await abbauen(tester);
  });

  testWidgets('geloeschter Ordner: seine Karten lassen sich samt Ordner zurueckholen', (tester) async {
    await starten(tester, [scan('OP01-016', 't', 10), scan('OP01-003', 'default', 5)]);
    await tippe(tester, reiter('Sammlung'));
    final ordner = find.widgetWithText(ActionChip, 'Ordner');
    await tester.dragUntilVisible(
        ordner, find.ancestor(of: find.byType(FilterChip).first, matching: find.byType(ListView)).first, const Offset(-60, 0));
    await weiter(tester);
    await tippe(tester, ordner);
    await tippe(tester, find.descendant(of: find.widgetWithText(ListTile, 'Tausch'), matching: find.byIcon(Icons.delete_outline)));
    expect(find.textContaining('unter „Gelöschte Karten"'), findsOneWidget);
    await tippe(tester, find.text('Löschen'));
    var stand = await gespeichert(tester);
    expect(stand.folders.map((f) => f.name), ['Meine Sammlung']);
    expect(stand.deleted.single.ordnerName, 'Tausch');

    await tester.binding.handlePopRoute();
    await weiter(tester);
    await tippe(tester, find.text('Gelöscht · 1'));
    await tippe(tester, find.byTooltip('In die Sammlung zurückholen'));
    stand = await gespeichert(tester);
    expect(stand.folders.map((f) => (f.id, f.name)), [('default', 'Meine Sammlung'), ('t', 'Tausch')]);
    expect(stand.scans.map((s) => (s.cardId, s.folderId)), [('OP01-016', 't'), ('OP01-003', 'default')]);
    await abbauen(tester);
  });

  testWidgets('ohne Netz: die Meta steht aus den mitgelieferten Dateien', (tester) async {
    await starten(tester, [scan('OP01-025', 'default', 20)]);
    await tippe(tester, reiter('Decks'));
    for (var i = 0; i < 200 && find.text('#1').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.byType(MetaView), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('Quelle: Limitless'), findsOneWidget);
    await abbauen(tester);
  });
}
