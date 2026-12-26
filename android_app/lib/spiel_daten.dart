import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'card_versions.dart';
import 'druck_karte.dart';
import 'price_history.dart';
import 'price_store.dart';
import 'spiel.dart';
import 'spiel_meta.dart';

/// Die Dateien eines Spiels, wie scripts/spiele/lauf.js sie veroeffentlicht.
enum SpielDatei {
  katalog('Kartenkatalog'),
  preise('Preise'),
  versionen('Cardmarket-Versionen'),
  meta('Ranglisten'),
  precons('Precon-Decks');

  final String label;
  const SpielDatei(this.label);
}

/// Was ein Abgleich mit dem Netz ergeben hat.
class Abgleich {
  /// Dateien, die sich geaendert haben und jetzt neu auf dem Geraet liegen.
  final Set<SpielDatei> neu;

  /// Grund, warum nicht alles geladen wurde, oder null.
  final String? fehler;

  const Abgleich({this.neu = const {}, this.fehler});
}

/// Karten, Preise und Ranglisten der Spiele ausser One Piece.
///
/// Anders als bei One Piece liegt nichts davon in der App - Magic allein sind 5 MB. Beim
/// ersten Oeffnen eines Spiels wird es geladen, danach ist alles auf dem Geraet und auch ohne
/// Netz da. Ein kleines Verzeichnis (index.json) nennt je Datei eine Pruefsumme; geladen wird
/// nur, was sich geaendert hat - an einem gewoehnlichen Tag die Preise.
class SpielLager {
  static const standardBasis = 'https://raw.githubusercontent.com/FeyzAras/onepiece-scanner/daten';

  final Spiel spiel;
  final String basis;
  final Future<Directory> Function() _ordner;

  SpielLager(this.spiel, {this.basis = standardBasis, Future<Directory> Function()? ordner})
      : _ordner = ordner ?? (() => _standardOrdner(spiel));

  static Future<Directory> _standardOrdner(Spiel spiel) async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}spiele${Platform.pathSeparator}${spiel.id}');
  }

  Future<File> _datei(String name) async => File('${(await _ordner()).path}${Platform.pathSeparator}$name');
  Future<File> _gz(SpielDatei d) => _datei('${d.name}.json.gz');

  /// Preisverlaeufe je Set, mit eigenem Ordner je Spiel. Die Vorsilbe "set-" steht im
  /// Dateinamen, weil das Magic-Set CON sonst einen unter Windows verbotenen Namen ergaebe.
  late final HistoryStore historie = HistoryStore(
    basis: '$basis/${spiel.id}/verlauf/set-',
    ordner: () async => Directory('${(await _ordner()).path}${Platform.pathSeparator}verlauf'),
  );

  // ------------------------------------------------------------------------ Lesen

  /// Liest eine Datei in einem eigenen Isolate. Null, wenn sie fehlt oder unbrauchbar ist.
  Future<T?> _lesen<T>(SpielDatei d, T? Function(String text) lesen) async {
    try {
      final pfad = (await _gz(d)).path;
      if (!await File(pfad).exists()) return null;
      return await Isolate.run(() => lesen(entpacke(File(pfad).readAsBytesSync())));
    } catch (_) {
      return null;
    }
  }

  static String entpacke(Uint8List bytes) => utf8.decode(gzip.decode(bytes));

  Future<bool> hatKatalog() async => (await _gz(SpielDatei.katalog)).exists();

  /// Vergisst alles Geladene, damit [abgleichen] von vorn beginnt - falls eine Datei auf dem
  /// Geraet unlesbar geworden ist. Die Sammlung liegt woanders und bleibt.
  Future<void> verwerfen() async {
    for (final f in [await _datei('stand.json'), for (final d in SpielDatei.values) await _gz(d)]) {
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {
        // Dann wird sie gleich ueberschrieben
      }
    }
  }

  /// Traegt die Datei ein Format, das diese App-Version lesen kann? Entpackt nur den Anfang.
  static bool passtZurApp(SpielDatei d, Uint8List bytes) {
    if (d != SpielDatei.katalog) return true;
    try {
      final filter = RawZLibFilter.inflateFilter()
        ..process(bytes, 0, bytes.length < 1024 ? bytes.length : 1024);
      final anfang = utf8.decode(filter.processed(flush: false) ?? const [], allowMalformed: true);
      return anfang.startsWith('{"v":1,');
    } catch (_) {
      return false;
    }
  }

  Future<SpielKatalog?> katalog() => _lesen(SpielDatei.katalog, SpielKatalog.parse);
  Future<LivePrices?> preise() => _lesen(SpielDatei.preise, LivePrices.parse);
  Future<VersionsDaten?> versionen() => _lesen(SpielDatei.versionen, VersionsDaten.parse);
  Future<SpielMeta?> meta() => _lesen(SpielDatei.meta, SpielMeta.parse);
  Future<List<Precon>?> precons() => _lesen(SpielDatei.precons, Precon.parseAll);

  // ------------------------------------------------------------------------ Laden

  Future<Map<String, String>> _stand() async {
    try {
      final j = jsonDecode(await (await _datei('stand.json')).readAsString());
      return j is Map ? {for (final e in j.entries) '${e.key}': '${e.value}'} : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _schreiben(File datei, List<int> bytes) async {
    await datei.parent.create(recursive: true);
    // Erst vollstaendig schreiben, dann umbenennen - ein Abbruch hinterlaesst die alte Datei
    final zwischen = File('${datei.path}.tmp');
    await zwischen.writeAsBytes(bytes, flush: true);
    await zwischen.rename(datei.path);
  }

  Future<Abgleich>? _laeuft;

  /// Vergleicht mit dem Netz und laedt, was sich geaendert hat. Wirft nie.
  ///
  /// [fortschritt] bekommt geladene und gesamte Bytes. Ein zweiter Aufruf waehrend eines
  /// laufenden bekommt dessen Ergebnis.
  Future<Abgleich> abgleichen({void Function(int geladen, int gesamt)? fortschritt}) =>
      _laeuft ??= _abgleichen(fortschritt).whenComplete(() => _laeuft = null);

  Future<Abgleich> _abgleichen(void Function(int geladen, int gesamt)? fortschritt) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..autoUncompress = true;
    final neu = <SpielDatei>{};
    try {
      final index = jsonDecode(utf8.decode(await _holen(client, '$basis/index.json')));
      final eintrag = index is Map && index['spiele'] is Map ? (index['spiele'] as Map)[spiel.id] : null;
      final dateien = eintrag is Map ? eintrag['dateien'] : null;
      if (dateien is! Map) return const Abgleich(fehler: 'Für dieses Spiel sind noch keine Daten veröffentlicht.');

      final stand = await _stand();
      final offen = <({SpielDatei datei, String sha, int groesse})>[];
      for (final d in SpielDatei.values) {
        final e = dateien[d.name];
        if (e is! Map || e['sha'] is! String) continue;
        final sha = e['sha'] as String;
        if (stand[d.name] == sha && await (await _gz(d)).exists()) continue;
        offen.add((datei: d, sha: sha, groesse: e['groesse'] is num ? (e['groesse'] as num).toInt() : 0));
      }
      final gesamt = offen.fold(0, (s, o) => s + o.groesse);
      var fertig = 0;
      for (final o in offen) {
        final bytes = await _holen(
          client,
          '$basis/${spiel.id}/${o.datei.name}.json.gz',
          melden: (n) => fortschritt?.call(fertig + n, gesamt),
        );
        if (!sha256.convert(bytes).toString().startsWith(o.sha)) {
          // Gerade wird ein neuer Stand veroeffentlicht - beim naechsten Mal passt es wieder
          return Abgleich(neu: neu, fehler: '${o.datei.label}: unvollständig geladen');
        }
        if (!passtZurApp(o.datei, bytes)) {
          // Den alten Stand behalten: Er ist lesbar, der neue erst nach einem Update der App
          return Abgleich(neu: neu, fehler: '${o.datei.label}: Bitte aktualisiere zuerst die App.');
        }
        await _schreiben(await _gz(o.datei), bytes);
        fertig += o.groesse;
        stand[o.datei.name] = o.sha;
        await _schreiben(await _datei('stand.json'), utf8.encode(jsonEncode(stand)));
        neu.add(o.datei);
      }
      return Abgleich(neu: neu);
    } on _HttpFehler catch (e) {
      return Abgleich(neu: neu, fehler: 'Der Server antwortet mit Fehler ${e.code}.');
    } on SocketException {
      return Abgleich(neu: neu, fehler: 'Keine Verbindung zum Internet.');
    } on TimeoutException {
      return Abgleich(neu: neu, fehler: 'Die Verbindung ist zu langsam.');
    } catch (e) {
      return Abgleich(neu: neu, fehler: 'Laden fehlgeschlagen ($e).');
    } finally {
      client.close(force: true);
    }
  }

  /// Mit Zeitlimit je Datenpaket statt fuer die ganze Datei: Eine langsame Leitung darf
  /// lange brauchen, eine haengende nicht.
  static Future<Uint8List> _holen(HttpClient client, String url, {void Function(int geladen)? melden}) async {
    final anfrage = await client.getUrl(Uri.parse(url));
    final antwort = await anfrage.close().timeout(const Duration(seconds: 20));
    if (antwort.statusCode != 200) throw _HttpFehler(antwort.statusCode);
    final aus = BytesBuilder(copy: false);
    await for (final teil in antwort.timeout(const Duration(seconds: 30))) {
      aus.add(teil);
      melden?.call(aus.length);
    }
    return aus.takeBytes();
  }
}

class _HttpFehler implements Exception {
  final int code;
  const _HttpFehler(this.code);
}
