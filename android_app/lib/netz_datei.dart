import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Eine Datendatei von One Piece aus dem Repository: mitgeliefert, zuletzt geladen oder frisch.
///
/// Gelesen wird immer neben der Oberflaeche (eigenes Isolate). Allein die Decklisten sind 2 MB
/// gross; auf dem Oberflaechen-Thread gelesen, stand die App beim Start sichtbar still.
///
/// Zwischenspeicher sind Dateien, nicht SharedPreferences: Die laedt Android beim Start ganz
/// in den Arbeitsspeicher und schreibt sie bei jeder Aenderung ganz neu - also bei jedem Scan.
class NetzDatei<T extends Object> {
  final String url;

  /// Dateiname auf dem Geraet.
  final String name;

  /// Mitgelieferter Stand, falls es einen gibt.
  final String? asset;

  final T? Function(String roh) parse;
  final Future<Directory> Function() _ordner;

  NetzDatei({
    required this.url,
    required this.name,
    required this.parse,
    this.asset,
    Future<Directory> Function()? ordner,
  }) : _ordner = ordner ?? getApplicationSupportDirectory;

  Future<String> _pfad() async => '${(await _ordner()).path}${Platform.pathSeparator}$name';

  /// Der in die App eingebackene Stand - funktioniert immer, auch ohne Netz.
  Future<T?> gebuendelt() async => asset == null ? null : ausAsset(asset!, parse);

  /// Liest eine mitgelieferte Datei neben der Oberflaeche. Null, wenn sie unbrauchbar ist.
  static Future<T?> ausAsset<T extends Object>(String asset, T? Function(String roh) parse) async {
    try {
      final daten = await rootBundle.load(asset);
      final bytes = daten.buffer.asUint8List(daten.offsetInBytes, daten.lengthInBytes);
      return await Isolate.run(() => parse(utf8.decode(bytes)));
    } catch (_) {
      return null;
    }
  }

  /// Der zuletzt heruntergeladene Stand.
  Future<T?> gespeichert() async {
    try {
      return await _lesen(await _pfad(), parse);
    } catch (_) {
      return null;
    }
  }

  /// Der beste Stand ohne Netz.
  Future<T?> vorhanden() async => await gespeichert() ?? await gebuendelt();

  /// Holt den aktuellen Stand und legt ihn ab. Null, wenn das nicht klappt oder sich nichts
  /// geaendert hat - dann bleibt der vorhandene.
  ///
  /// Mit Zeitlimits: Ohne sie haelt eine haengende Verbindung (WLAN mit Anmeldeseite) alles
  /// auf, was dahinter wartet.
  Future<T?> abrufen() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final sammler = BytesBuilder(copy: false);
      await response.forEach(sammler.add).timeout(const Duration(seconds: 45));
      String? pfad;
      try {
        pfad = await _pfad();
      } catch (_) {
        // Ohne Zwischenspeicher geht es trotzdem weiter
      }
      return await _uebernehmen(sammler.takeBytes(), pfad, parse);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // Statisch, damit nur Pfad, Daten und Lesefunktion ins andere Isolate wandern

  static Future<T?> _lesen<T extends Object>(String pfad, T? Function(String) parse) async =>
      await File(pfad).exists() ? Isolate.run(() => parse(File(pfad).readAsStringSync())) : null;

  static Future<T?> _uebernehmen<T extends Object>(Uint8List neu, String? pfad, T? Function(String) parse) =>
      Isolate.run(() {
        if (pfad != null && _gleich(File(pfad), neu)) return null;
        final daten = parse(utf8.decode(neu));
        if (daten == null || pfad == null) return daten;
        try {
          // Erst vollstaendig schreiben, dann umbenennen - ein Abbruch hinterlaesst die alte Datei
          final zwischen = File('$pfad.tmp')..parent.createSync(recursive: true);
          zwischen
            ..writeAsBytesSync(neu, flush: true)
            ..renameSync(pfad);
        } catch (_) {
          // Beim naechsten Mal wieder
        }
        return daten;
      });

  static bool _gleich(File alt, Uint8List neu) {
    if (!alt.existsSync() || alt.lengthSync() != neu.length) return false;
    final bytes = alt.readAsBytesSync();
    for (var i = 0; i < neu.length; i++) {
      if (bytes[i] != neu[i]) return false;
    }
    return true;
  }
}
