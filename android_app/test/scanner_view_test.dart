import 'dart:async';

import 'package:camera/camera.dart' show CameraPreview;
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/scanner_view.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_matcher.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Eine Kamera ohne Geraet: merkt sich, was von ihr verlangt wird, und liefert Bilder auf Zuruf.
class _Kamera extends CameraPlatform {
  final protokoll = <String>[];
  final fehler = StreamController<CameraErrorEvent>.broadcast();
  StreamController<CameraImageData>? bilder;
  bool lampeGeht = true;
  bool startGeht = true;
  int _nr = 0;

  @override
  Future<List<CameraDescription>> availableCameras() async =>
      const [CameraDescription(name: '0', lensDirection: CameraLensDirection.back, sensorOrientation: 90)];

  @override
  Future<int> createCameraWithSettings(CameraDescription c, MediaSettings s) async {
    protokoll.add('auf ${s.resolutionPreset?.name}');
    if (!startGeht) throw CameraException('belegt', 'Kamera belegt');
    return ++_nr;
  }

  @override
  Future<void> initializeCamera(int id, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int id) =>
      Stream.value(CameraInitializedEvent(id, 1280, 720, ExposureMode.auto, true, FocusMode.auto, true));

  @override
  Stream<CameraErrorEvent> onCameraError(int id) => fehler.stream;

  @override
  Stream<CameraClosingEvent> onCameraClosing(int id) => const Stream.empty();

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(int id, {CameraImageStreamOptions? options}) =>
      (bilder = StreamController()).stream;

  @override
  Future<void> setFlashMode(int id, FlashMode mode) async {
    protokoll.add('lampe ${mode.name}');
    // Das Plugin wirft nicht, es meldet
    if (!lampeGeht) fehler.add(CameraErrorEvent(id, 'keine Lampe'));
  }

  @override
  Widget buildPreview(int id) => const ColoredBox(color: Colors.green);

  @override
  Future<void> dispose(int id) async => protokoll.add('zu');

  void bild() => bilder!.add(CameraImageData(
        format: const CameraImageFormat(ImageFormatGroup.nv21, raw: 17),
        width: 4,
        height: 2,
        planes: [CameraImagePlane(bytes: Uint8List(12), bytesPerRow: 4)],
      ));
}

void main() {
  late _Kamera kamera;
  late String text;
  var dauer = Duration.zero;

  setUpAll(echteSchriftLaden);
  setUp(() {
    kamera = _Kamera();
    CameraPlatform.instance = kamera;
    text = '';
    dauer = Duration.zero;
  });

  Future<void> weiter(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  final aktiv = ValueNotifier(true);
  var vorgabeGetippt = 0;

  Future<List<MatchResult>> starten(WidgetTester tester, {String spiel = 'ff', double schrift = 1, Angaben vorgabe = Angaben.leer}) async {
    aktiv.value = true;
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = schrift;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('google_mlkit_text_recognizer'),
      (ruf) async {
        if (ruf.method != 'vision#startTextRecognizer') return null;
        if (dauer > Duration.zero) await Future<void>.delayed(dauer);
        return {'text': text, 'blocks': <Object>[]};
      },
    );
    final treffer = <MatchResult>[];
    final matcher = SpielMatcher(musterKatalog(spiel));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: aktiv,
          builder: (_, an, _) => ScannerView(
            spiel: Spiel.finde(spiel)!,
            matcher: matcher,
            activeFolderName: 'Meine sehr lang benannte Sammlung',
            onScanned: treffer.add,
            onPickFolder: () {},
            onKarteSuchen: () {},
            onFoil: (_) {},
            vorgabe: vorgabe,
            onVorgabe: () => vorgabeGetippt++,
            aktiv: an,
          ),
        ),
      ),
    ));
    await weiter(tester);
    return treffer;
  }

  /// Ein Bild, nachdem der Mindestabstand zum letzten vergangen ist.
  Future<void> bild(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(kFrameInterval + const Duration(milliseconds: 20)));
    kamera.bild();
    await weiter(tester);
  }

  Future<void> abbauen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('Zwei Bilder derselben Karte ergeben genau eine Aufnahme', (tester) async {
    final treffer = await starten(tester);
    expect(kamera.protokoll, ['auf veryHigh']);
    expect(find.text('Scannt automatisch'), findsOneWidget);
    text = 'Tifa\nRe-137C/16-099C';
    await bild(tester);
    expect(find.text('Prüfe RE-137 …'), findsOneWidget);
    await bild(tester);
    expect(treffer.map((t) => t.card.id), ['RE-137']);
    expect(find.text('Schon drin – noch eine? Auf + tippen'), findsOneWidget);
    await bild(tester);
    expect(treffer, hasLength(1));
    await abbauen(tester);
  });

  testWidgets('Unter einem Dialog wird nichts aufgenommen', (tester) async {
    final treffer = await starten(tester);
    text = 'Tifa\nRe-137C/16-099C';
    unawaited(showDialog<void>(
      context: tester.element(find.byType(ScannerView)),
      builder: (_) => const AlertDialog(title: Text('Darüber')),
    ));
    await weiter(tester);
    for (var i = 0; i < 3; i++) {
      await bild(tester);
    }
    expect(treffer, isEmpty);
    Navigator.of(tester.element(find.text('Darüber'))).pop();
    await tester.pump(const Duration(milliseconds: 400));
    await bild(tester);
    await bild(tester);
    expect(treffer, hasLength(1));
    await abbauen(tester);
  });

  testWidgets('Langsames Handy: Nach einem Abbruch bekommt die Texterkennung mehr Zeit', (tester) async {
    final treffer = await starten(tester);
    text = 'Tifa\nRe-137C/16-099C';
    dauer = kErkennungLimit + const Duration(seconds: 2);
    await bild(tester);
    await tester.pump(dauer);
    expect(find.text('Scannt automatisch'), findsOneWidget, reason: 'abgebrochen und neu gestartet');
    await bild(tester);
    await tester.pump(dauer);
    await weiter(tester);
    expect(find.text('Prüfe RE-137 …'), findsOneWidget);
    await bild(tester);
    await tester.pump(dauer);
    await weiter(tester);
    expect(treffer, hasLength(1));
    await abbauen(tester);
  });

  testWidgets('Lampe: an, aus, und nach einem Reiterwechsel wieder an', (tester) async {
    await starten(tester);
    await tester.tap(find.byTooltip('Lampe einschalten'));
    await weiter(tester);
    expect(kamera.protokoll.last, 'lampe torch');
    aktiv.value = false;
    await weiter(tester);
    expect(kamera.protokoll.last, 'zu');
    aktiv.value = true;
    await weiter(tester);
    expect(kamera.protokoll.sublist(kamera.protokoll.length - 2), ['auf veryHigh', 'lampe torch']);
    await tester.tap(find.byTooltip('Lampe ausschalten'));
    await weiter(tester);
    expect(kamera.protokoll.last, 'lampe off');
    expect(find.byTooltip('Lampe einschalten'), findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('Handy ohne Lampe: ein Hinweis, der Knopf bleibt aus', (tester) async {
    kamera.lampeGeht = false;
    await starten(tester);
    await tester.tap(find.byTooltip('Lampe einschalten'));
    await weiter(tester);
    expect(find.text('Die Lampe lässt sich hier nicht einschalten.'), findsOneWidget);
    expect(find.byTooltip('Lampe einschalten'), findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('Verlassen der App: Kamera zu, beim Wiederkommen ohne Lampe', (tester) async {
    await starten(tester);
    await tester.tap(find.byTooltip('Lampe einschalten'));
    await weiter(tester);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await weiter(tester);
    expect(kamera.protokoll.last, 'zu');
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await weiter(tester);
    expect(kamera.protokoll.last, 'auf veryHigh');
    expect(find.byTooltip('Lampe einschalten'), findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('Schnelles Hin und Her der Reiter: nie zwei Kameras zugleich', (tester) async {
    await starten(tester);
    for (var i = 0; i < 5; i++) {
      aktiv.value = !aktiv.value;
      await tester.pump(const Duration(milliseconds: 1));
    }
    aktiv.value = true;
    await weiter(tester);
    var offen = 0;
    for (final p in kamera.protokoll) {
      offen += p.startsWith('auf') ? 1 : (p == 'zu' ? -1 : 0);
      expect(offen, inInclusiveRange(0, 1), reason: '${kamera.protokoll}');
    }
    expect(offen, 1);
    await abbauen(tester);
  });

  testWidgets('Kamera startet nicht: Meldung und neuer Versuch', (tester) async {
    kamera.startGeht = false;
    await starten(tester);
    expect(find.text('Kamera konnte nicht gestartet werden'), findsOneWidget);
    kamera.startGeht = true;
    await tester.tap(find.text('Erneut versuchen'));
    await weiter(tester);
    expect(find.text('Scannt automatisch'), findsOneWidget);
    expect(find.text('Kamera konnte nicht gestartet werden'), findsNothing);
    await abbauen(tester);
  });

  testWidgets('Vorgabe fuer neue Karten: steht unten links, der Pausenknopf bleibt in der Mitte', (tester) async {
    for (final (vorgabe, text) in const [
      (Angaben.leer, 'Sprache, Zustand'),
      (Angaben(sprache: Sprache.zhs, zustand: Zustand.nm), 'Chinesisch (vereinfacht) · NM'),
    ]) {
      await starten(tester, vorgabe: vorgabe, schrift: 1.3);
      expect(tester.takeException(), isNull);
      vorgabeGetippt = 0;
      await tester.tap(find.text(text));
      expect(vorgabeGetippt, 1);
      expect(tester.getCenter(find.byIcon(Icons.pause)).dx, closeTo(180, 0.5));
      await abbauen(tester);
    }
  });

  testWidgets('Kopfzeile: passt auf 360 dp mit 130 % Schrift, das Kamerabild ragt nicht hinein', (tester) async {
    for (final s in ['ff', 'pkm']) {
      await starten(tester, spiel: s, schrift: 1.3);
      expect(tester.takeException(), isNull);
      final bild = find.ancestor(of: find.byType(CameraPreview), matching: find.byType(FittedBox));
      expect(tester.widget<FittedBox>(bild).clipBehavior, Clip.hardEdge);
      await abbauen(tester);
    }
  });
}
