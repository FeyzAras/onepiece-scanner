import 'dart:async';
import 'dart:typed_data';

// ignore: implementation_imports
import 'package:camera_android_camerax/src/camerax_library.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/sparsame_kamera.dart';

/// Ein Kamerabild. Zaehlt mit, was mit ihm geschieht.
// ignore: must_be_immutable
class _Bild extends Fake implements ImageProxy {
  int gelesen = 0, geschlossen = 0;

  @override
  int get width => 4;
  @override
  int get height => 2;
  @override
  Future<List<PlaneProxy>> getPlanes() async {
    gelesen++;
    return const [];
  }

  @override
  Future<void> close() async => geschlossen++;
}

void main() {
  late StreamController<CameraImageData> ziel;
  late List<CameraImageData> angekommen;
  var umgewandelt = 0;

  setUp(() {
    umgewandelt = 0;
    angekommen = [];
    ziel = StreamController();
    PigeonOverrides.imageProxyUtils_getNv21Buffer = (b, h, _) async {
      umgewandelt++;
      return Uint8List(b * h * 3 ~/ 2);
    };
  });
  tearDown(() {
    PigeonOverrides.pigeon_reset();
    SparsameKamera.bildGebraucht = null;
  });

  test('Nur gebrauchte Bilder werden umgewandelt, zurueckgegeben werden alle', () async {
    ziel.stream.listen(angekommen.add);
    var gebraucht = false;
    SparsameKamera.bildGebraucht = () => gebraucht;
    final bilder = [_Bild(), _Bild(), _Bild()];
    await SparsameKamera.verarbeite(bilder[0], ziel);
    gebraucht = true;
    await SparsameKamera.verarbeite(bilder[1], ziel);
    gebraucht = false;
    await SparsameKamera.verarbeite(bilder[2], ziel);
    await pumpEventQueue();
    expect(umgewandelt, 1);
    expect(bilder.map((b) => b.gelesen), [0, 1, 0]);
    expect(bilder.map((b) => b.geschlossen), [1, 1, 1], reason: 'sonst liefert die Kamera kein weiteres');
    expect(angekommen.single.format.group, ImageFormatGroup.nv21);
    expect((angekommen.single.width, angekommen.single.height, angekommen.single.planes.single.bytesPerRow), (4, 2, 4));
  });

  test('Ohne Scanner kommt jedes Bild an, ohne Zuhoerer keines', () async {
    final ohne = _Bild();
    await SparsameKamera.verarbeite(ohne, ziel);
    expect((ohne.gelesen, ohne.geschlossen), (0, 1));
    ziel.stream.listen(angekommen.add);
    await SparsameKamera.verarbeite(_Bild(), ziel);
    await pumpEventQueue();
    expect(angekommen, hasLength(1));
  });

  test('Ein Fehler beim Umwandeln haelt die Kamera nicht an', () async {
    ziel.stream.listen(angekommen.add);
    PigeonOverrides.imageProxyUtils_getNv21Buffer = (_, _, _) async => throw StateError('kaputt');
    final bild = _Bild();
    await SparsameKamera.verarbeite(bild, ziel);
    expect(bild.geschlossen, 1);
    expect(angekommen, isEmpty);
  });
}
