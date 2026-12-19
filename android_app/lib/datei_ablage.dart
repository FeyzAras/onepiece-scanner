import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Ergebnis von [DateiAblage.inDownloads].
class GespeicherteDatei {
  /// Tatsaechlicher Name - Android haengt bei gleichem Namen " (1)" an.
  final String name;

  /// Adresse zum Oeffnen (content://...).
  final String uri;

  const GespeicherteDatei(this.name, this.uri);
}

/// Dateien ablegen: im Download-Ordner des Geraets oder ueber den Teilen-Dialog.
///
/// "Speichern" schreibt ueber den MediaStore direkt nach "Download" - ohne Berechtigung
/// und ohne Dateiauswahl, wie ein Browser-Download. Das gibt es erst ab Android 10;
/// darunter bleibt das Teilen.
class DateiAblage {
  static const _kanal = MethodChannel('de.feyzaras.onepiece_scanner/dateien');

  /// Inhalt als Bytes. Text wird UTF-8; [mitBom] setzt die Kennung davor, an der Excel
  /// UTF-8 erkennt - nur fuer die Excel-Tabelle, Cardmarket-Werkzeuge stolpern darueber.
  static Uint8List bytes(String text, {bool mitBom = false}) =>
      Uint8List.fromList([if (mitBom) ...const [0xEF, 0xBB, 0xBF], ...utf8.encode(text)]);

  /// Speichert im Download-Ordner. Null, wenn das Geraet es nicht kann (Android 9 und
  /// aelter) - dann bleibt das Teilen. Wirft bei echten Fehlern (Speicher voll).
  static Future<GespeicherteDatei?> inDownloads({
    required String name,
    required String mime,
    required Uint8List inhalt,
  }) async {
    try {
      final r = await _kanal.invokeMapMethod<String, dynamic>('speichern', {
        'name': name,
        'mime': mime,
        'bytes': inhalt,
      });
      if (r == null) return null;
      return GespeicherteDatei('${r['name'] ?? name}', '${r['uri'] ?? ''}');
    } on PlatformException catch (e) {
      if (e.code == 'ALT') return null;
      rethrow;
    } on MissingPluginException {
      return null;
    }
  }

  /// Oeffnet eine gespeicherte Datei mit einer passenden App. false, wenn es keine gibt.
  static Future<bool> oeffnen(GespeicherteDatei datei, String mime) async {
    try {
      return await _kanal.invokeMethod<bool>('oeffnen', {'uri': datei.uri, 'mime': mime}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Teilt eine Datei ueber den Dialog des Geraets (Mail, Drive, WhatsApp ...).
  static Future<void> teilen({
    required String name,
    required String mime,
    required Uint8List inhalt,
    String? text,
  }) async {
    final dir = await getTemporaryDirectory();
    final datei = File('${dir.path}${Platform.pathSeparator}$name');
    await datei.writeAsBytes(inhalt, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(datei.path, mimeType: mime)],
      subject: name,
      text: text,
    ));
  }
}
