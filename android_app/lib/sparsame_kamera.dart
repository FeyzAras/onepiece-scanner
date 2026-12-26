import 'dart:async';

import 'package:camera_android_camerax/camera_android_camerax.dart';
// Die Bausteine des Plugins sind nicht oeffentlich. Die Version ist deshalb in pubspec.yaml
// genau festgelegt - bei einem Wechsel diese Datei gegen onStreamedFrameAvailable pruefen.
// ignore: implementation_imports
import 'package:camera_android_camerax/src/camerax_library.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';

/// Kamera, die nur die Bilder herausgibt, die auch ausgewertet werden.
///
/// Das Plugin wandelt jedes Bild der Vorschau um - bis zu 30 in der Sekunde, jedes Mal auf dem
/// Haupt-Thread, auf dem auch die Oberflaeche laeuft. Bei 1280x720 sind das gut 3 MB je Bild,
/// bei 1920x1080 ueber 7 MB (erst die drei Ebenen einzeln, dann noch einmal als NV21). Der
/// Scanner braucht aber hoechstens drei bis acht davon in der Sekunde. Hier wird deshalb vor
/// dem Kopieren gefragt; ein ueberzaehliges Bild geht ungelesen zurueck.
class SparsameKamera extends AndroidCameraCameraX {
  /// Wird das naechste Bild gebraucht? Der Scanner setzt das, solange er laeuft.
  static bool Function()? bildGebraucht;

  /// Ersetzt auf Android das Plugin. Vor dem ersten Kamerastart aufrufen.
  static void einrichten() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) CameraPlatform.instance = SparsameKamera();
  }

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(int cameraId, {CameraImageStreamOptions? options}) {
    late final StreamController<CameraImageData> ziel;
    StreamSubscription<CameraImageData>? plugin;
    var getauscht = false;
    ziel = StreamController(
      onListen: () {
        // Den Aufbau macht das Plugin selbst. Sein erstes Bild zeigt, dass er fertig ist - dann
        // uebernimmt der sparsame Abnehmer. Klappt das nicht, laeuft alles wie ohne diese Klasse.
        plugin = super.onStreamedFrameAvailable(cameraId, options: options).listen((bild) {
          if (!getauscht && bild.format.group == ImageFormatGroup.nv21) {
            getauscht = true;
            unawaited(_uebernehmen(ziel));
          }
          ziel.add(bild);
        }, onError: ziel.addError);
      },
      onCancel: () => plugin?.cancel(),
    );
    return ziel.stream;
  }

  /// Mit der Kamera geht auch die Lampe aus. Das Plugin merkt sich aber "an" und schaltete sie
  /// bei der naechsten Kamera nicht mehr ein.
  @override
  Future<void> dispose(int cameraId) async {
    try {
      await setFlashMode(cameraId, FlashMode.off);
    } catch (_) {
      // Dann war sie nie an
    }
    await super.dispose(cameraId);
  }

  Future<void> _uebernehmen(StreamController<CameraImageData> ziel) async {
    try {
      await imageAnalysis?.setAnalyzer(Analyzer(analyze: (_, bild) => unawaited(verarbeite(bild, ziel))));
    } catch (_) {
      // Kamera inzwischen geschlossen
    }
  }

  /// Gibt [bild] als NV21 an [ziel] weiter, wenn es gebraucht wird. Zurueck an die Kamera geht
  /// es in jedem Fall - sonst kaeme kein weiteres.
  @visibleForTesting
  static Future<void> verarbeite(ImageProxy bild, StreamController<CameraImageData> ziel) async {
    try {
      if (!ziel.hasListener || !(bildGebraucht?.call() ?? true)) return;
      final bytes = await ImageProxyUtils.getNv21Buffer(bild.width, bild.height, await bild.getPlanes());
      if (!ziel.hasListener) return;
      ziel.add(CameraImageData(
        format: const CameraImageFormat(ImageFormatGroup.nv21, raw: AndroidCameraCameraX.imageProxyFormatNv21),
        planes: [CameraImagePlane(bytes: bytes, bytesPerRow: bild.width, bytesPerPixel: 1)],
        width: bild.width,
        height: bild.height,
      ));
    } catch (_) {
      // Ein verlorenes Bild ist egal, das naechste kommt gleich
    } finally {
      try {
        await bild.close();
      } catch (_) {
        // Schon freigegeben
      }
    }
  }
}
