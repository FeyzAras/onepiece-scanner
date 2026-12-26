import 'dart:io';

import 'package:flutter/services.dart';

/// Laedt Roboto und die Material-Symbole aus dem Flutter-SDK. Die Ersatzschrift der Tests ist
/// etwa doppelt so breit wie die echte - damit sagt "passt auf 360 dp" nichts aus.
Future<void> echteSchriftLaden() async {
  final wurzel = Platform.environment['FLUTTER_ROOT'];
  if (wurzel == null) return;
  final ordner = '$wurzel/bin/cache/artifacts/material_fonts';
  Future<ByteData> lies(String name) async => ByteData.sublistView(await File('$ordner/$name').readAsBytes());

  final roboto = FontLoader('Roboto');
  for (final schnitt in ['Regular', 'Medium', 'Bold']) {
    roboto.addFont(lies('Roboto-$schnitt.ttf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(lies('MaterialIcons-Regular.otf'))).load();
}
