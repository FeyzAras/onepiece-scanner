import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/export_blatt.dart';

import 'hilfe/schrift.dart';

/// Das Blatt "Exportieren" auf 360 dp und mit 130 % Schrift: Die Knoepfe stehen fest unten.
/// Seit es die Reihenfolge gibt, ist der Inhalt hoeher als ein Handy.
void main() {
  setUpAll(echteSchriftLaden);
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  CollectionEntry eintrag(String id, String selten) => CollectionEntry(
        card: OpCard(
            id: id, baseId: id, alt: false, name: 'Karte $id', rarity: selten, cardType: 'CHARACTER', colors: const ['Red'], costLife: 4, effect: ''),
        folderId: 'default',
        how: 'scan',
        at: DateTime.utc(2027, 1, 2),
      );

  Future<void> oeffne(WidgetTester tester, {double hoehe = 2340, List<ScanFolder>? ordner}) async {
    tester.view.physicalSize = Size(1080, hoehe);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => zeigeExportBlatt(
              context,
              eintraege: [eintrag('OP01-013', 'C'), eintrag('OP01-120', 'SEC')],
              ordner: ordner ?? const [ScanFolder(id: 'default', name: 'Meine Sammlung')],
              preisVon: (_) => 1,
              wahlVon: (_) => null,
              versionVon: (_) => null,
            ),
            child: const Text('los'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('los'));
    await tester.pumpAndSettle();
  }

  testWidgets('"Speichern" und "Teilen" sind ohne Blaettern zu erreichen', (tester) async {
    await oeffne(tester, ordner: [
      for (var i = 0; i < 12; i++) ScanFolder(id: i == 0 ? 'default' : 'o$i', name: 'Ordner mit langem Namen $i'),
    ]);
    final unten = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    for (final text in ['Speichern (2)', 'Teilen']) {
      expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
      expect(tester.getBottomLeft(find.text(text)).dy, lessThan(unten), reason: text);
    }
  });

  testWidgets('Auch auf einem sehr niedrigen Bildschirm laeuft nichts ueber', (tester) async {
    await oeffne(tester, hoehe: 1500);
    expect(find.text('Speichern (2)').hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Nach Set'), 80, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Nach Set'));
    await tester.pumpAndSettle();
    expect(find.text('Nach Set und Nummer, wie im Sammelalbum.'), findsOneWidget);
  });

  testWidgets('Kopieren der Wunschliste: seltenste Karte zuerst', (tester) async {
    String? kopiert;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (ruf) async {
      if (ruf.method == 'Clipboard.setData') kopiert = (ruf.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await oeffne(tester);
    await tester.tap(find.text('Cardmarket-Wunschliste (Text)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kopieren'));
    await tester.pumpAndSettle();
    expect(kopiert!.split('\n').first, contains('OP01-120'));
  });
}
