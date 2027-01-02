import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'collection_export.dart';
import 'collection_import.dart';
import 'collection_store.dart';
import 'spiel.dart';

/// Der Ordner fuer die Sicherungen ist weg, oder Android laesst die App nicht mehr hinein.
class OrdnerFehlt implements Exception {
  const OrdnerFehlt();

  @override
  String toString() => 'Der Ordner ist nicht mehr erreichbar.';
}

/// Zugriff auf den gewaehlten Ordner (SicherungChannel.kt). Zum Testen ableitbar.
class SicherungsOrdner {
  const SicherungsOrdner();

  static const _kanal = MethodChannel('de.feyzaras.onepiece_scanner/sicherung');

  Future<T?> _rufen<T>(String methode, Map<String, Object> argumente) async {
    try {
      return await _kanal.invokeMethod<T>(methode, argumente);
    } on PlatformException catch (e) {
      if (e.code == 'ORDNER') throw const OrdnerFehlt();
      rethrow;
    }
  }

  /// Oeffnet die Ordnerauswahl von Android. Null = abgebrochen.
  Future<({String ordner, String name})?> waehlen() async {
    final m = await _rufen<Map<Object?, Object?>>('waehlen', const {});
    final ordner = m?['ordner'], name = m?['name'];
    return ordner is String ? (ordner: ordner, name: name is String ? name : 'Gewählter Ordner') : null;
  }

  /// Gibt das Recht am Ordner zurueck. Die Dateien darin bleiben.
  Future<void> loesen(String ordner) => _rufen<void>('loesen', {'ordner': ordner});

  Future<List<({String datei, String name, int? groesse})>> liste(String ordner) async {
    final liste = await _rufen<List<Object?>>('liste', {'ordner': ordner}) ?? const [];
    return [
      for (final m in liste)
        if (m case {'datei': final String datei, 'name': final String name})
          (datei: datei, name: name, groesse: switch (m['groesse']) { final int g => g, _ => null }),
    ];
  }

  /// Legt eine neue Datei an und gibt ihre Adresse zurueck.
  Future<String> schreiben(String ordner, String name, Uint8List bytes) async {
    final m = await _rufen<Map<Object?, Object?>>('schreiben', {'ordner': ordner, 'name': name, 'bytes': bytes});
    return '${m?['datei'] ?? ''}';
  }

  Future<Uint8List> lesen(String datei) async => await _rufen<Uint8List>('lesen', {'datei': datei}) ?? Uint8List(0);

  Future<void> loeschen(String datei) => _rufen<void>('loeschen', {'datei': datei});
}

/// Eine Sicherungsdatei im Ordner. Spiel und Zeitpunkt stehen in ihrem Namen.
@immutable
class Sicherungsdatei {
  final String datei;
  final String name;
  final Spiel spiel;
  final DateTime am;
  final int? groesse;

  const Sicherungsdatei({required this.datei, required this.name, required this.spiel, required this.am, this.groesse});

  static final _muster = RegExp(r'^([a-z]+)-autosicherung-(\d{4})-(\d\d)-(\d\d)_(\d\d)-(\d\d)-(\d\d)\.json$');

  /// "onepiece-autosicherung-2026-12-27_18-30-05.json". Ein anderes Wort als bei den Exporten
  /// von Hand ("onepiece-sammlung-sicherung-…"), damit beides nie verwechselt wird.
  static String dateiname(Spiel spiel, DateTime am) {
    String zwei(int n) => n.toString().padLeft(2, '0');
    return '${spiel.dateiName}-autosicherung-${am.year}-${zwei(am.month)}-${zwei(am.day)}'
        '_${zwei(am.hour)}-${zwei(am.minute)}-${zwei(am.second)}.json';
  }

  /// Null bei jeder Datei, die nicht aus der automatischen Sicherung stammt.
  static Sicherungsdatei? aus(String datei, String name, {int? groesse}) {
    final m = _muster.firstMatch(name);
    if (m == null) return null;
    final spiel = Spiel.alle.where((s) => s.dateiName == m[1]).firstOrNull;
    if (spiel == null) return null;
    int zahl(int i) => int.parse(m[i]!);
    return Sicherungsdatei(
      datei: datei,
      name: name,
      spiel: spiel,
      am: DateTime(zahl(2), zahl(3), zahl(4), zahl(5), zahl(6), zahl(7)),
      groesse: groesse,
    );
  }

  /// Welche Dateien weg koennen. Es bleiben je Spiel die neueste Datei der letzten [tage] Tage
  /// mit Sicherung und die neueste der letzten [monate] Monate mit Sicherung.
  ///
  /// Gezaehlt werden Tage *mit Sicherung*, nicht Kalendertage: Wer die App zwei Monate nicht
  /// benutzt, verliert dadurch nichts.
  static List<Sicherungsdatei> ueberzaehlige(Iterable<Sicherungsdatei> dateien, {int tage = 7, int monate = 12}) {
    final weg = <Sicherungsdatei>[];
    final jeSpiel = <String, List<Sicherungsdatei>>{};
    for (final d in dateien) {
      jeSpiel.putIfAbsent(d.spiel.id, () => []).add(d);
    }
    for (final liste in jeSpiel.values) {
      liste.sort((a, b) => b.am.compareTo(a.am));
      final gesehenTage = <DateTime>{}, gesehenMonate = <DateTime>{};
      for (final d in liste) {
        final neuerTag = gesehenTage.length < tage && gesehenTage.add(DateTime(d.am.year, d.am.month, d.am.day));
        final neuerMonat = gesehenMonate.length < monate && gesehenMonate.add(DateTime(d.am.year, d.am.month));
        if (!neuerTag && !neuerMonat) weg.add(d);
      }
    }
    return weg;
  }
}

/// Automatische Sicherung aller Sammlungen in einen Ordner, den der Nutzer waehlt.
///
/// Gesichert wird, wenn die App in den Hintergrund geht, beim Start und nach dem Verlassen eines
/// Spiels (ausgeloest von der Startseite) - aber nur, was sich seit der letzten Sicherung
/// geaendert hat. Jede Sicherung ist eine neue Datei.
///
/// Aufgeraeumt werden nur Dateien, die diese Installation selbst geschrieben hat ([_eigene]).
/// So bleibt nach einer Neuinstallation oder bei zwei Handys mit demselben Ordner alles liegen,
/// was von woanders stammt.
class AutoSicherung extends ChangeNotifier {
  AutoSicherung({this.zugriff = const SicherungsOrdner(), DateTime Function()? jetzt}) : _jetzt = jetzt ?? DateTime.now;

  final SicherungsOrdner zugriff;
  final DateTime Function() _jetzt;

  static const _schluessel = 'autosicherung';

  String? _ordner;
  String _ordnerName = '';
  DateTime? _zuletzt;
  String? _fehler;
  int _laeuft = 0;

  /// Je Spiel die Pruefsumme des zuletzt gesicherten Zustands.
  Map<String, String> _gesichert = {};

  /// Selbst geschriebene Dateien, die noch im Ordner liegen: Name -> Adresse.
  Map<String, String> _eigene = {};

  bool _entsorgt = false;

  @override
  void dispose() {
    _entsorgt = true;
    super.dispose();
  }

  /// Eine Sicherung kann noch laufen, wenn die Seite schon zu ist.
  @override
  void notifyListeners() {
    if (!_entsorgt) super.notifyListeners();
  }

  bool get an => _ordner != null;
  String get ordnerName => _ordnerName;

  /// Wann zuletzt eine Datei geschrieben wurde.
  DateTime? get zuletzt => _zuletzt;

  /// Warum die letzte Sicherung scheiterte. Null = alles in Ordnung.
  String? get fehler => _fehler;
  bool get laeuft => _laeuft > 0;

  Future<void> laden() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final j = jsonDecode(prefs.getString(_schluessel) ?? 'null');
      if (j is! Map) return;
      Map<String, String> karte(Object? m) => m is Map ? {for (final e in m.entries) '${e.key}': '${e.value}'} : {};
      _ordner = j['ordner'] is String ? j['ordner'] as String : null;
      _ordnerName = '${j['name'] ?? ''}';
      _zuletzt = j['zuletzt'] is int ? DateTime.fromMillisecondsSinceEpoch(j['zuletzt'] as int) : null;
      _fehler = j['fehler'] is String ? j['fehler'] as String : null;
      _gesichert = karte(j['gesichert']);
      _eigene = karte(j['eigene']);
    } catch (_) {
      // Unlesbar: wie ausgeschaltet
    }
    notifyListeners();
  }

  Future<void> _merken() async {
    final prefs = await SharedPreferences.getInstance();
    if (_ordner == null) {
      await prefs.remove(_schluessel);
    } else {
      await prefs.setString(
        _schluessel,
        jsonEncode({
          'ordner': _ordner,
          'name': _ordnerName,
          'zuletzt': ?_zuletzt?.millisecondsSinceEpoch,
          'fehler': ?_fehler,
          'gesichert': _gesichert,
          'eigene': _eigene,
        }),
      );
    }
    notifyListeners();
  }

  /// Fragt nach dem Ordner und sichert sofort. false = abgebrochen.
  Future<bool> ordnerWaehlen() async {
    final neu = await zugriff.waehlen();
    if (neu == null) return false;
    await _nacheinander(() async {
      final alt = _ordner;
      if (alt != null && alt != neu.ordner) await _loesen(alt);
      if (alt != neu.ordner) _eigene = {};
      _ordner = neu.ordner;
      _ordnerName = neu.name;
      _gesichert = {};
      _zuletzt = null;
      _fehler = null;
      await _merken();
    });
    await sichern();
    return true;
  }

  /// Schaltet die Sicherung ab. Die Dateien im Ordner bleiben.
  Future<void> ausschalten() => _nacheinander(() async {
        final alt = _ordner;
        _ordner = null;
        _ordnerName = '';
        _zuletzt = null;
        _fehler = null;
        _gesichert = {};
        _eigene = {};
        await _merken();
        if (alt != null) await _loesen(alt);
      });

  Future<void> _loesen(String ordner) async {
    try {
      await zugriff.loesen(ordner);
    } catch (_) {
      // Das Recht verfaellt spaetestens mit der App
    }
  }

  Future<void> _warteschlange = Future.value();

  /// Nie zwei Laeufe gleichzeitig: Beide saehen denselben alten Stand und schrieben doppelt.
  Future<T> _nacheinander<T>(Future<T> Function() arbeit) {
    final lauf = _warteschlange.then((_) => arbeit());
    _warteschlange = lauf.then((_) {}, onError: (_) {});
    return lauf;
  }

  /// Sichert alle Spiele, deren Sammlung sich geaendert hat. Gibt zurueck, wie viele Dateien
  /// geschrieben wurden; ob etwas schiefging, steht in [fehler].
  ///
  /// [alle]: auch unveraenderte ("Jetzt sichern"). [pruefen]: erst nachsehen, ob der Ordner noch
  /// da ist und die eigenen Dateien enthaelt - geloeschte werden neu geschrieben.
  Future<int> sichern({bool alle = false, bool pruefen = false}) =>
      _nacheinander(() => _sichern(alle: alle, pruefen: pruefen));

  Future<int> _sichern({required bool alle, required bool pruefen}) async {
    final ordner = _ordner;
    if (ordner == null) return 0;
    var geschrieben = 0;
    final vorherFehler = _fehler;
    _laeuft++;
    if (alle) notifyListeners();
    try {
      if (pruefen || vorherFehler != null) {
        final da = {for (final d in await zugriff.liste(ordner)) d.name};
        _eigene.removeWhere((name, _) => !da.contains(name));
        final spiele = {for (final n in _eigene.keys) ?Sicherungsdatei.aus('', n)?.spiel.id};
        _gesichert.removeWhere((id, _) => !spiele.contains(id));
      }
      for (final spiel in Spiel.alle) {
        final roh = await CollectionStore.exportRaw(spiel: spiel);
        if (roh == null || roh.isEmpty) continue;
        final summe = await _pruefsumme(roh);
        if (!alle && _gesichert[spiel.id] == summe) continue;
        final am = _jetzt();
        final inhalt = await _inhalt(roh, am);
        if (inhalt == null) continue;
        final name = Sicherungsdatei.dateiname(spiel, am);
        _eigene[name] = await zugriff.schreiben(ordner, name, inhalt);
        _gesichert[spiel.id] = summe;
        _zuletzt = am;
        geschrieben++;
      }
      _fehler = null;
    } on OrdnerFehlt {
      _fehler = 'Der Ordner ist nicht mehr erreichbar. Wähle ihn neu aus.';
    } on PlatformException catch (e) {
      _fehler = 'Die Datei ließ sich nicht schreiben: ${e.message ?? e.code}';
    } catch (e) {
      _fehler = 'Die Sicherung ist gescheitert: $e';
    } finally {
      _laeuft--;
    }
    if (geschrieben > 0) await _aufraeumen();
    if (geschrieben > 0 || alle || pruefen || _fehler != vorherFehler) await _merken();
    return geschrieben;
  }

  // Statisch, damit nur der Text ins andere Isolate wandert

  static Future<String> _pruefsumme(String roh) =>
      CollectionStore.imHintergrund(roh.length, () => sha256.convert(utf8.encode(roh)).toString());

  /// Null bei Leerem und Unlesbarem: Es wuerde nach und nach die guten Sicherungen verdraengen.
  static Future<Uint8List?> _inhalt(String roh, DateTime am) => CollectionStore.imHintergrund(
      roh.length,
      () => CollectionStore.parse(roh)?.hatInhalt ?? false
          ? utf8.encode(CollectionExport.buildBackupJson(roh, at: am))
          : null);

  /// Entfernt alte Dateien dieser Installation. Nur nach einem erfolgreichen Schreiben.
  Future<void> _aufraeumen() async {
    final eigene = [for (final e in _eigene.entries) ?Sicherungsdatei.aus(e.value, e.key)];
    for (final d in Sicherungsdatei.ueberzaehlige(eigene)) {
      try {
        await zugriff.loeschen(d.datei);
      } catch (_) {
        // Schon weg oder gerade nicht moeglich: Eine Datei zu viel schadet nicht
      }
      _eigene.remove(d.name);
    }
  }

  /// Alle automatischen Sicherungen im Ordner, neueste zuerst - auch die von einem anderen
  /// Handy oder aus der Zeit vor einer Neuinstallation.
  Future<List<Sicherungsdatei>> dateien() async {
    final ordner = _ordner;
    if (ordner == null) return const [];
    return [
      for (final d in await zugriff.liste(ordner)) ?Sicherungsdatei.aus(d.datei, d.name, groesse: d.groesse),
    ]..sort((a, b) => b.am.compareTo(a.am));
  }

  /// Liest eine Sicherung. Null, wenn sie unlesbar ist oder zu einem anderen Spiel gehoert.
  Future<({String roh, CollectionState stand})?> oeffnen(Sicherungsdatei d) async {
    final roh = CollectionImport.zustandAusSicherung(utf8.decode(await zugriff.lesen(d.datei), allowMalformed: true));
    if (roh == null || CollectionStore.spielVon(roh) != d.spiel.id) return null;
    final stand = CollectionStore.parse(roh);
    return stand == null || !stand.hatInhalt ? null : (roh: roh, stand: stand);
  }
}
