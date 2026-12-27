import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'card_model.dart';
import 'collection_view.dart';
import 'spiel.dart';
import 'zielpreis.dart';

/// Einstellungen des Preisalarms.
class PreisAlarmEinstellungen {
  /// Mitteilungen eingeschaltet.
  final bool an;

  /// Ab dieser Aenderung je Karte (Euro) wird gemeldet - und gilt die Aenderung in der
  /// Liste als auffaellig.
  final double schwelle;

  /// Auch melden, wenn eine Karte um die Schwelle guenstiger wird.
  final bool auchFallend;

  const PreisAlarmEinstellungen({this.an = false, this.schwelle = 1.0, this.auchFallend = false});

  static const kleinsteSchwelle = 0.05;

  int get schwelleCent => (schwelle * 100).round().clamp((kleinsteSchwelle * 100).round(), 1000000);

  PreisAlarmEinstellungen mit({bool? an, double? schwelle, bool? auchFallend}) => PreisAlarmEinstellungen(
        an: an ?? this.an,
        schwelle: schwelle ?? this.schwelle,
        auchFallend: auchFallend ?? this.auchFallend,
      );

  static PreisAlarmEinstellungen ausJson(Object? j) {
    if (j is! Map) return const PreisAlarmEinstellungen();
    final cent = j['schwelleCent'];
    return PreisAlarmEinstellungen(
      an: j['an'] == true,
      schwelle: cent is num && cent > 0 ? cent / 100 : 1.0,
      auchFallend: j['auchFallend'] == true,
    );
  }
}

/// Eine Karte, die die Hintergrundpruefung beobachtet.
class BeobachteteKarte {
  final String id;
  final String baseId;
  final String name;

  /// Exemplare in der Sammlung. 0 bei Karten, die nur ein [ziel] haben - fuer sie gilt die
  /// allgemeine Schwelle nicht.
  final int anzahl;

  /// Vom Nutzer gewaehlte Cardmarket-Version (Produktnummer). Dann zaehlt deren Preis aus
  /// versions.json, sonst der Tagespreis der Karte aus prices.json - wie in der App.
  final int? wahl;
  final Zielpreis? ziel;

  const BeobachteteKarte({
    required this.id,
    required this.baseId,
    required this.name,
    required this.anzahl,
    this.wahl,
    this.ziel,
  });

  Map<String, Object> toJson() => {
        'id': id,
        'baseId': baseId,
        'name': name,
        'anzahl': anzahl,
        'wahl': ?wahl,
        'ziel': ?ziel?.toJson(),
      };
}

/// Eine Meldung der Hintergrundpruefung - auch dann gespeichert, wenn die Mitteilung
/// selbst nicht erscheinen durfte.
class PreisMeldung {
  /// Preisstand, an dem die Aenderung auffiel (ISO).
  final String datum;

  /// Vergleichsstand (ISO), oder leer.
  final String seit;
  final String id;
  final String name;
  final int vorherCent;
  final int jetztCent;
  final int anzahl;

  /// Der erreichte Zielpreis. Null bei einer Meldung des allgemeinen Preisalarms.
  final Zielpreis? ziel;

  const PreisMeldung({
    required this.datum,
    required this.seit,
    required this.id,
    required this.name,
    required this.vorherCent,
    required this.jetztCent,
    required this.anzahl,
    this.ziel,
  });

  double get vorher => vorherCent / 100;
  double get jetzt => jetztCent / 100;
  double get differenz => (jetztCent - vorherCent) / 100;

  static PreisMeldung? ausJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], vorher = j['vorher'], jetzt = j['jetzt'];
    if (id is! String || vorher is! num || jetzt is! num) return null;
    return PreisMeldung(
      datum: '${j['datum'] ?? ''}',
      seit: '${j['seit'] ?? ''}',
      id: id,
      name: '${j['name'] ?? id}',
      vorherCent: vorher.toInt(),
      jetztCent: jetzt.toInt(),
      anzahl: j['anzahl'] is num ? (j['anzahl'] as num).toInt() : 1,
      ziel: switch ((j['lage'], j['grenze'])) {
        ('u', final num grenze) => Zielpreis(unterCent: grenze.toInt()),
        ('o', final num grenze) => Zielpreis(ueberCent: grenze.toInt()),
        _ => null,
      },
    );
  }
}

/// Die Dateien, ueber die App und Hintergrundpruefung sprechen. Sie liegen im
/// App-Verzeichnis unter "preisalarm/" - die Pruefung laeuft in Kotlin
/// (PreisAlarmWorker), ohne die Flutter-Seite zu starten:
///
/// * `beobachtung.json` (App -> Pruefung): Einstellungen, die Karten der Sammlung und die
///   Karten mit Zielpreis
/// * `stand.json` (beide): Vergleichspreis je Karte in Cent - beim Einschalten der
///   aktuelle, danach der zuletzt gemeldete (Regeln in PreisAlarmLogik.vergleichen). Unter
///   `ziele` merkt sich die Pruefung, welche Zielpreise schon erreicht sind
/// * `meldungen.json` (Pruefung -> App): was zuletzt aufgefallen ist
class PreisAlarmDateien {
  final Future<Directory> Function() _ordner;

  PreisAlarmDateien({Future<Directory> Function()? ordner}) : _ordner = ordner ?? _standardOrdner;

  /// Jedes Spiel hat seinen eigenen Alarm. One Piece liegt direkt im Ordner, wie seit der
  /// ersten Fassung, die anderen darin in einem Unterordner mit ihrer Kennung.
  factory PreisAlarmDateien.fuer(Spiel spiel) => spiel.istOnePiece
      ? PreisAlarmDateien()
      : PreisAlarmDateien(
          ordner: () async => Directory('${(await _standardOrdner()).path}${Platform.pathSeparator}${spiel.id}'));

  /// Derselbe Ordner wie auf der Android-Seite (`filesDir/preisalarm`). Erst die
  /// Android-Seite fragen - dann kann der Pfad gar nicht auseinanderlaufen.
  static Future<Directory> _standardOrdner() async {
    final pfad = await PreisAlarmKanal.ordner();
    if (pfad != null && pfad.isNotEmpty) return Directory(pfad);
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}preisalarm');
  }

  Future<File> _datei(String name) async {
    final ordner = await _ordner();
    return File('${ordner.path}${Platform.pathSeparator}$name');
  }

  Future<Object?> _lesen(String name) async {
    try {
      final datei = await _datei(name);
      if (!await datei.exists()) return null;
      return jsonDecode(await datei.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// Erst vollstaendig schreiben, dann umbenennen - die Pruefung liest nie eine halbe Datei.
  Future<void> _schreiben(String name, Object inhalt) async {
    final datei = await _datei(name);
    await datei.parent.create(recursive: true);
    final zwischen = File('${datei.path}.tmp');
    await zwischen.writeAsString(jsonEncode(inhalt), flush: true);
    await zwischen.rename(datei.path);
  }

  Future<PreisAlarmEinstellungen> einstellungen() async => PreisAlarmEinstellungen.ausJson(await _lesen('beobachtung.json'));

  /// Verfolgt die Pruefung in diesem Spiel noch Zielpreise? So kann es sein, obwohl die Sammlung
  /// keine mehr hat: wenn sie bei geschlossenem Spiel durch eine Sicherung ersetzt wurde.
  Future<bool> beobachtetZiele() async => switch (await _lesen('beobachtung.json')) {
        {'karten': final List karten} => karten.any((k) => k is Map && k['ziel'] != null),
        _ => false,
      };

  Future<void> beobachtungSchreiben(PreisAlarmEinstellungen e, List<BeobachteteKarte> karten) => _schreiben('beobachtung.json', {
        'v': 1,
        'an': e.an,
        'schwelleCent': e.schwelleCent,
        'auchFallend': e.auchFallend,
        'karten': [for (final k in karten) k.toJson()],
      });

  /// Legt den Vergleichsstand fest - beim Einschalten der aktuelle, damit die erste Meldung
  /// nicht Aenderungen aus der Zeit enthaelt, in der der Alarm aus war. [wahl] nennt die
  /// Version, zu der ein Preis gehoert; wechselt sie spaeter, vergleicht die Pruefung nicht
  /// ueber den Wechsel hinweg.
  ///
  /// Was die Pruefung ueber die Zielpreise weiss, bleibt stehen - sonst kaeme fuer jedes schon
  /// erreichte Ziel eine zweite Meldung.
  Future<void> standSchreiben(String asOf, Map<String, int> preiseCent, {Map<String, int> wahl = const {}}) async {
    final bisher = await _lesen('stand.json');
    await _schreiben('stand.json', {
      'asOf': asOf,
      'preise': preiseCent,
      'wahl': wahl,
      if (bisher case {'ziele': final Map ziele}) 'ziele': ziele,
    });
  }

  /// Neueste Meldung zuerst.
  Future<List<PreisMeldung>> meldungen() async {
    final j = await _lesen('meldungen.json');
    final liste = j is Map ? j['meldungen'] : null;
    if (liste is! List) return const [];
    return liste.map(PreisMeldung.ausJson).whereType<PreisMeldung>().toList();
  }

  Future<void> meldungenLoeschen() async {
    try {
      final datei = await _datei('meldungen.json');
      if (await datei.exists()) await datei.delete();
    } catch (_) {
      // nichts zu tun
    }
  }

  /// Preisstand (ISO) der neuesten Meldung, die der Nutzer schon gesehen hat. Was danach
  /// kam, zaehlt in der Sammlung als "neu".
  Future<String> gesehen() async {
    final j = await _lesen('gesehen.json');
    return j is Map ? '${j['bis'] ?? ''}' : '';
  }

  Future<void> gesehenSetzen(String datum) => _schreiben('gesehen.json', {'bis': datum});

  /// Wie viele Meldungen neuer sind als die zuletzt gesehene.
  static int neue(List<PreisMeldung> meldungen, String gesehen) =>
      meldungen.where((m) => m.datum.compareTo(gesehen) > 0).length;

  /// Die Karten fuer die Pruefung: je Karte der Sammlung eine, mit Anzahl und Wahl, dazu die
  /// Karten mit Zielpreis, die nicht in der Sammlung liegen. Kennt [karteVon] eine davon nicht
  /// mehr, faellt sie hier weg - gespeichert bleibt ihr Ziel.
  static List<BeobachteteKarte> beobachtungAus(
    List<CollectionEntry> sammlung,
    Map<String, int> versionWahl, {
    Map<String, Zielpreis> ziele = const {},
    OpCard? Function(String id)? karteVon,
  }) {
    final anzahl = <String, int>{};
    final karten = <String, OpCard>{};
    for (final e in sammlung) {
      anzahl[e.card.id] = (anzahl[e.card.id] ?? 0) + 1;
      karten[e.card.id] = e.card;
    }
    for (final id in ziele.keys) {
      final karte = karten[id] ?? karteVon?.call(id);
      if (karte != null) karten[id] = karte;
    }
    final ids = karten.keys.toList()..sort();
    return [
      for (final id in ids)
        BeobachteteKarte(
          id: id,
          baseId: karten[id]!.baseId,
          name: karten[id]!.name,
          anzahl: anzahl[id] ?? 0,
          wahl: versionWahl[id],
          ziel: ziele[id],
        ),
    ];
  }
}

/// Bruecke zur Android-Seite (PreisAlarm.kt). Jeder Aufruf faengt fehlende Gegenstellen
/// ab - in Tests und auf anderen Plattformen gibt es keine.
class PreisAlarmKanal {
  static const _kanal = MethodChannel('de.feyzaras.onepiece_scanner/preisalarm');

  /// Ziel einer angetippten Preisalarm-Mitteilung (PreisAlarm.ZIEL_PREISE), bei den anderen
  /// Spielen mit Kennung: "preisaenderungen:mtg".
  static const zielPreise = 'preisaenderungen';

  /// Das Spiel, zu dem ein Ziel gehoert. Null, wenn die App das Ziel nicht kennt.
  static Spiel? spielZumZiel(String ziel) {
    if (ziel == zielPreise) return Spiel.onePiece;
    return ziel.startsWith('$zielPreise:') ? Spiel.finde(ziel.substring(zielPreise.length + 1)) : null;
  }

  static Future<T?> _rufen<T>(String methode, [Object? argumente]) async {
    try {
      return await _kanal.invokeMethod<T>(methode, argumente);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<String?> ordner() => _rufen<String>('ordner');

  /// Hintergrundpruefung einplanen (alle 6 Stunden, nur mit Netz) oder abbestellen. Es ist
  /// ein Auftrag fuer alle Spiele: Abbestellt wird er erst, wenn kein Spiel mehr den Alarm an
  /// oder einen Zielpreis hat - das entscheidet die Android-Seite anhand der Dateien.
  static Future<void> planen(bool an) => _rufen<void>('planen', {'an': an});

  /// Duerfen Mitteilungen erscheinen?
  static Future<bool> erlaubt() async => await _rufen<bool>('erlaubt') ?? false;

  /// Fragt nach der Erlaubnis (Android 13+). true, wenn Mitteilungen danach erlaubt sind.
  static Future<bool> erlaubnisAnfragen() async => await _rufen<bool>('anfragen') ?? false;

  /// Oeffnet die Mitteilungs-Einstellungen der App.
  static Future<void> einstellungenOeffnen() => _rufen<void>('einstellungen');

  /// Zeigt eine Beispiel-Mitteilung fuer [spiel]. false, wenn sie nicht erscheinen darf.
  static Future<bool> probe({Spiel spiel = Spiel.onePiece}) async => await _rufen<bool>('probe', {'spiel': spiel.id}) ?? false;

  /// Wurde die App ueber eine Mitteilung geoeffnet? Dann das Ziel, einmalig.
  static Future<String?> startZiel() => _rufen<String>('startZiel');

  /// Ruft [beiZiel] auf, wenn bei laufender App eine Mitteilung angetippt wird.
  static void horchen(void Function(String ziel) beiZiel) {
    _kanal.setMethodCallHandler((call) async {
      if (call.method == 'ziel' && call.arguments is String) beiZiel(call.arguments as String);
      return null;
    });
  }
}
