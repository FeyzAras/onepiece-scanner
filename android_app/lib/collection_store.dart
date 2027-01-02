import 'dart:convert';
import 'dart:isolate';

import 'package:shared_preferences/shared_preferences.dart';

import 'angaben.dart';
import 'my_decks.dart';
import 'spiel.dart';
import 'zielpreis.dart';

/// Ein Ordner, in den gescannte Karten einsortiert werden.
class ScanFolder {
  final String id;
  final String name;

  const ScanFolder({required this.id, required this.name});

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  static ScanFolder? fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String?;
    final name = j['name'] as String?;
    if (id == null || name == null) return null;
    return ScanFolder(id: id, name: name);
  }
}

/// Ein gespeicherter Scan. Gespeichert wird nur die Karten-ID plus Metadaten;
/// die vollen Kartendaten kommen beim Laden aus dem mitgelieferten Katalog.
class StoredScan {
  final String cardId;
  final String folderId;

  /// Weitere Ordner, in denen dieselbe Karte steht. Seit v0.24.
  ///
  /// Es bleibt ein einziger Eintrag - Anzahl, Wert und Fortschritt zaehlen sie dadurch von
  /// selbst nur einmal. Fassungen bis v0.23 uebergehen die Angabe; die Karte bleibt ihnen in
  /// [folderId] erhalten.
  final List<String> auchIn;
  final String how;
  final DateTime at;

  /// Sprache, Zustand, zum Tauschen. Seit v0.20.
  final Angaben angaben;

  StoredScan({
    required this.cardId,
    required this.folderId,
    this.auchIn = const [],
    required this.how,
    required this.at,
    this.angaben = Angaben.leer,
  });

  /// Alle Ordner der Karte, ihr eigentlicher zuerst.
  List<String> get ordner => [folderId, ...auchIn];

  /// Dieselbe Karte in anderen Ordnern. [ordner] darf nicht leer sein.
  StoredScan inOrdnern(List<String> ordner) => StoredScan(
      cardId: cardId, folderId: ordner.first, auchIn: ordner.sublist(1), how: how, at: at, angaben: angaben);

  /// Fertig zum Speichern, einmal erzeugt und behalten: Geschrieben wird nach jedem Scan die ganze
  /// Sammlung, auch wenn sie Zehntausende Karten hat.
  late final String json = jsonEncode(toJson());

  Map<String, dynamic> toJson() => {
        'id': cardId,
        'folder': folderId,
        if (auchIn.isNotEmpty) 'auch': auchIn,
        'how': how,
        'at': at.millisecondsSinceEpoch,
        ...angaben.toJson(),
      };

  static StoredScan? fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String?;
    if (id == null) return null;
    final ordner = (j['folder'] ?? CollectionStore.defaultFolderId) as String;
    final auch = j['auch'];
    return StoredScan(
      cardId: id,
      folderId: ordner,
      auchIn: auch is List ? [for (final a in {...auch.whereType<String>()}) if (a != ordner) a] : const [],
      how: (j['how'] ?? 'number') as String,
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
      angaben: Angaben.fromJson(j),
    );
  }
}

/// Eine aus der Sammlung entfernte Karte - fuer die Seite "Gelöschte Karten".
///
/// Karten, die zusammen entfernt wurden, tragen denselben Zeitpunkt [geloeschtAm].
class GeloeschteKarte {
  final StoredScan scan;

  /// Name des Ordners beim Entfernen. Der Ordner selbst kann inzwischen fehlen.
  final String ordnerName;
  final DateTime geloeschtAm;

  GeloeschteKarte({required this.scan, required this.ordnerName, required this.geloeschtAm});

  /// Wie [StoredScan.json].
  late final String json = jsonEncode(toJson());

  Map<String, dynamic> toJson() => {
        ...scan.toJson(),
        'fn': ordnerName,
        'weg': geloeschtAm.millisecondsSinceEpoch,
      };

  static GeloeschteKarte? fromJson(Map<String, dynamic> j) {
    final scan = StoredScan.fromJson(j);
    final weg = j['weg'];
    if (scan == null || weg is! num) return null;
    return GeloeschteKarte(
      scan: scan,
      ordnerName: j['fn'] is String ? j['fn'] as String : '',
      geloeschtAm: DateTime.fromMillisecondsSinceEpoch(weg.toInt()),
    );
  }
}

class CollectionState {
  final List<ScanFolder> folders;
  final String activeFolderId;
  final List<StoredScan> scans;

  /// Vom Nutzer gewaehlte Cardmarket-Version, nach Karten-ID: die Produktnummer
  /// (idProduct). Seit v0.13.
  ///
  /// Die Produktnummer bleibt, waehrend sich Preise taeglich aendern - anders als ein
  /// Betrag (friert ein) oder ein Listenplatz (zeigt auf eine andere Version, sobald sich
  /// zwei Versionen im Preis ueberholen).
  final Map<String, int> versionChoice;

  /// Die Wahl bis v0.12: Platz in der aufsteigend sortierten Preisliste. Wird beim
  /// Start einmalig in [versionChoice] uebersetzt und danach nicht mehr geschrieben.
  final Map<String, int> priceChoice;

  /// Aus einer frueheren Fassung uebernommene Betraege. Werden beim ersten Oeffnen in
  /// einen Platz umgerechnet, sobald die Versionsliste vorliegt.
  final Map<String, double> legacyPriceAmounts;

  /// Eintraege, die sich nicht als Scan lesen liessen (fehlende ID, falscher Typ).
  ///
  /// Sie werden unveraendert aufbewahrt und beim naechsten Speichern wieder
  /// mitgeschrieben. Frueher fielen sie einfach weg - ein stiller Datenverlust,
  /// der sich erst bemerkbar machte, wenn Karten fehlten.
  final List<Map<String, dynamic>> unreadableScans;

  /// true, wenn gespeicherte Daten vorhanden, aber nicht lesbar waren. Der Rohtext
  /// wurde dann unter einem Sicherungsschluessel abgelegt und ist wiederherstellbar.
  final bool loadFailed;

  /// Gesuchte Karten: Karten-ID -> wie viele Exemplare noch fehlen.
  ///
  /// Liegt im selben Datensatz wie die Sammlung und steckt damit ohne Zutun in der
  /// JSON-Sicherung, im Wiederherstellen und im Rueckgaengig nach einem Import.
  final Map<String, int> wishlist;

  /// Selbst gebaute Decks. Ebenfalls im selben Datensatz, also in der Sicherung.
  final List<MeinDeck> myDecks;

  /// Verlauf der entfernten Karten, zuletzt entfernte zuerst. Seit v0.17. Im selben
  /// Datensatz wie die Sammlung, damit Karten und Verlauf nie auseinanderlaufen.
  final List<GeloeschteKarte> deleted;

  /// Zielpreise je Karten-ID, auch fuer Karten ausserhalb der Sammlung. Seit v0.21.
  final Map<String, Zielpreis> ziele;

  const CollectionState({
    required this.folders,
    required this.activeFolderId,
    required this.scans,
    this.versionChoice = const {},
    this.priceChoice = const {},
    this.legacyPriceAmounts = const {},
    this.unreadableScans = const [],
    this.loadFailed = false,
    this.wishlist = const {},
    this.myDecks = const [],
    this.deleted = const [],
    this.ziele = const {},
  });

  /// Ob darin etwas steht, das jemand vermissen wuerde. Ein leerer Zustand wird weder
  /// eingespielt noch automatisch gesichert.
  bool get hatInhalt =>
      scans.isNotEmpty || unreadableScans.isNotEmpty || wishlist.isNotEmpty || myDecks.isNotEmpty || ziele.isNotEmpty;
}

/// Speichert Ordner und gescannte Karten dauerhaft auf dem Geraet - je Spiel getrennt.
///
/// One Piece behaelt die Schluessel, unter denen seine Sammlung seit der ersten Version liegt;
/// die anderen Spiele haengen ihre Kennung an ([Spiel.bereich]).
class CollectionStore {
  static String _key(Spiel spiel) => 'collection_v2${spiel.bereich}';
  static const _legacyKey = 'scanned_cards_v1';
  static const defaultFolderId = 'default';
  static const defaultFolderName = 'Meine Sammlung';

  /// Stand vor dem letzten Import - fuer "rueckgaengig".
  static String _backupKey(Spiel spiel) => '${_key(spiel)}_backup';
  static String _backupAtKey(Spiel spiel) => '${_key(spiel)}_backup_at';

  /// Praefix fuer Rohtexte, die sich nicht lesen liessen.
  static String _brokenPrefix(Spiel spiel) => '${_key(spiel)}_broken_';

  /// Zu welchem Spiel ein gespeicherter Zustand gehoert. Fehlt die Angabe, ist es One Piece -
  /// Sicherungen bis v0.17 kennen kein anderes Spiel. Null, wenn der Text nicht lesbar ist.
  static String? spielVon(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      return j['spiel'] is String ? j['spiel'] as String : Spiel.onePiece.id;
    } catch (_) {
      return null;
    }
  }

  /// Liest den gespeicherten Zustand aus einem JSON-Text.
  ///
  /// Absichtlich nachsichtig: einzelne kaputte Eintraege sollen nicht den ganzen
  /// Bestand unlesbar machen. Gibt null zurueck, wenn der Text als Ganzes nicht
  /// zu gebrauchen ist - dann greift der Aufrufer zur Sicherung.
  ///
  /// Achtung: Fuer den Import ist diese Nachsicht zu gefaehrlich (eine leere Datei
  /// waere ein gueltiger leerer Zustand und wuerde die Sammlung loeschen). Dafuer
  /// gibt es [importRaw] mit einer strengeren Pruefung.
  static CollectionState? parse(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final folders = (map['folders'] as List? ?? [])
          .cast<Map<String, dynamic>>()
          .map(ScanFolder.fromJson)
          .whereType<ScanFolder>()
          .toList();

      final scans = <StoredScan>[];
      final unreadable = <Map<String, dynamic>>[];
      for (final entry in (map['scans'] as List? ?? [])) {
        if (entry is! Map) {
          continue;
        }
        final j = entry.cast<String, dynamic>();
        final scan = StoredScan.fromJson(j);
        if (scan != null) {
          scans.add(scan);
        } else {
          unreadable.add(j);
        }
      }
      // Eintraege, die eine frühere Fassung als unbekannt zurueckgelegt hat
      for (final entry in (map['unknown'] as List? ?? [])) {
        if (entry is Map) unreadable.add(entry.cast<String, dynamic>());
      }

      final version = <String, int>{};
      final rohVersion = map['versionChoice'];
      if (rohVersion is Map) {
        rohVersion.forEach((key, value) {
          final idProduct = value is num ? value.toInt() : null;
          if (idProduct != null && idProduct > 0) version['$key'] = idProduct;
        });
      }
      final choice = <String, int>{};
      (map['priceChoice'] as Map<String, dynamic>? ?? {}).forEach((key, value) {
        final index = (value as num?)?.toInt();
        if (index != null && index >= 0 && !version.containsKey(key)) choice[key] = index;
      });
      final legacy = <String, double>{};
      (map['prices'] as Map<String, dynamic>? ?? {}).forEach((key, value) {
        final amount = (value as num?)?.toDouble();
        if (amount != null && !choice.containsKey(key) && !version.containsKey(key)) legacy[key] = amount;
      });

      // Aeltere Staende kennen keine Wunschliste - dann bleibt sie leer
      final wunsch = <String, int>{};
      final rohWunsch = map['wishlist'];
      if (rohWunsch is Map) {
        rohWunsch.forEach((key, value) {
          final n = (value is num) ? value.toInt() : null;
          if (n != null && n > 0) wunsch['$key'] = n;
        });
      }

      final decks = <MeinDeck>[];
      for (final d in (map['myDecks'] as List? ?? [])) {
        if (d is! Map) continue;
        final deck = MeinDeck.fromJson(d.cast<String, dynamic>());
        if (deck != null) decks.add(deck);
      }

      // Ein kaputter Verlauf darf die Sammlung nicht unlesbar machen
      final geloescht = <GeloeschteKarte>[];
      final rohGeloescht = map['deleted'];
      if (rohGeloescht is List) {
        for (final g in rohGeloescht) {
          if (g is! Map || g['id'] is! String) continue;
          try {
            final karte = GeloeschteKarte.fromJson(g.cast<String, dynamic>());
            if (karte != null) geloescht.add(karte);
          } catch (_) {
            // Dieser eine Eintrag ist unlesbar - die anderen bleiben
          }
        }
      }

      final ziele = <String, Zielpreis>{};
      final rohZiele = map['ziele'];
      if (rohZiele is Map) {
        rohZiele.forEach((key, value) {
          final ziel = Zielpreis.fromJson(value);
          if (ziel != null) ziele['$key'] = ziel;
        });
      }

      return CollectionState(
        folders: folders.isEmpty ? _defaultFolders() : folders,
        activeFolderId: (map['active'] as String?) ?? defaultFolderId,
        scans: scans,
        versionChoice: version,
        priceChoice: choice,
        legacyPriceAmounts: legacy,
        unreadableScans: unreadable,
        wishlist: wunsch,
        myDecks: decks,
        deleted: geloescht,
        ziele: ziele,
      );
    } catch (_) {
      return null;
    }
  }

  /// Rechnet neben der Oberflaeche, wenn der Text gross genug ist ([laenge]) - sonst lohnt der Umweg
  /// nicht. [tun] darf nur festhalten, was sich ins andere Isolate schicken laesst.
  static Future<T> imHintergrund<T>(int laenge, T Function() tun) async => laenge > 300000 ? Isolate.run(tun) : tun();

  static Future<CollectionState> load({Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();

    final raw = prefs.getString(_key(spiel));
    if (raw != null && raw.isNotEmpty) {
      final parsed = await imHintergrund(raw.length, () => parse(raw));
      if (parsed != null) return parsed;

      // Beschaedigte Daten: NICHT stillschweigend verwerfen. Frueher wurde hier leer
      // gestartet und der naechste Speichervorgang ueberschrieb den Rohtext endgueltig.
      await _keepBroken(prefs, raw, spiel);
      return CollectionState(
        folders: _defaultFolders(),
        activeFolderId: defaultFolderId,
        scans: const [],
        loadFailed: true,
      );
    }

    // Aus der Vorversion uebernehmen, damit bereits gescannte Karten nicht verloren gehen
    final legacy = spiel.istOnePiece ? prefs.getString(_legacyKey) : null;
    if (legacy != null && legacy.isNotEmpty) {
      try {
        final list = (jsonDecode(legacy) as List).cast<Map<String, dynamic>>();
        final scans = list
            .map((j) => StoredScan(
                  cardId: (j['id'] ?? '') as String,
                  folderId: defaultFolderId,
                  how: (j['how'] ?? 'number') as String,
                  at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
                ))
            .where((s) => s.cardId.isNotEmpty)
            .toList();
        return CollectionState(folders: _defaultFolders(), activeFolderId: defaultFolderId, scans: scans);
      } catch (_) {}
    }

    return CollectionState(folders: _defaultFolders(), activeFolderId: defaultFolderId, scans: const []);
  }

  /// Legt einen unlesbaren Rohtext zur Seite. Hoechstens drei Stueck, damit die
  /// Einstellungsdatei nicht unbegrenzt waechst.
  static Future<void> _keepBroken(SharedPreferences prefs, String raw, Spiel spiel) async {
    final anfang = _brokenPrefix(spiel);
    final vorhanden = prefs.getKeys().where((k) => k.startsWith(anfang)).toList()..sort();
    for (final alt in vorhanden.take(vorhanden.length >= 3 ? vorhanden.length - 2 : 0)) {
      await prefs.remove(alt);
    }
    await prefs.setString('$anfang${DateTime.now().millisecondsSinceEpoch}', raw);
  }

  static List<ScanFolder> _defaultFolders() =>
      [const ScanFolder(id: defaultFolderId, name: defaultFolderName)];

  static String encode(CollectionState state, {Spiel spiel = Spiel.onePiece}) {
    final rest = jsonEncode({
      'v': 2,
      // Damit eine Sicherung nie in der Sammlung eines anderen Spiels landet
      if (!spiel.istOnePiece) 'spiel': spiel.id,
      'folders': state.folders.map((f) => f.toJson()).toList(),
      'active': state.activeFolderId,
      if (state.versionChoice.isNotEmpty) 'versionChoice': state.versionChoice,
      // Nur solange noch nicht uebersetzt (siehe CollectionState.priceChoice)
      if (state.priceChoice.isNotEmpty) 'priceChoice': state.priceChoice,
      if (state.unreadableScans.isNotEmpty) 'unknown': state.unreadableScans,
      if (state.wishlist.isNotEmpty) 'wishlist': state.wishlist,
      if (state.myDecks.isNotEmpty) 'myDecks': state.myDecks.map((d) => d.toJson()).toList(),
      if (state.ziele.isNotEmpty) 'ziele': {for (final z in state.ziele.entries) z.key: z.value.toJson()},
    });
    // Die Karten bringen ihren Text fertig mit (StoredScan.json) und werden nur noch eingesetzt
    return [
      rest.substring(0, rest.length - 1),
      ',"scans":[',
      state.scans.map((s) => s.json).join(','),
      ']',
      if (state.deleted.isNotEmpty) ...[',"deleted":[', state.deleted.map((g) => g.json).join(','), ']'],
      '}',
    ].join();
  }

  static Future<void> save(CollectionState state, {Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(spiel), encode(state, spiel: spiel));
  }

  /// Zahl der Karten je Spiel, fuer die Auswahl beim Start. Liest nur, was gespeichert ist -
  /// ein Spiel ohne Sammlung fehlt.
  static Future<Map<String, int>> kartenJeSpiel() async {
    final prefs = await SharedPreferences.getInstance();
    final aus = <String, int>{};
    for (final spiel in Spiel.alle) {
      final raw = prefs.getString(_key(spiel));
      if (raw == null || raw.isEmpty) continue;
      try {
        final anzahl = await imHintergrund(raw.length, () {
          final scans = (jsonDecode(raw) as Map)['scans'];
          return scans is List ? scans.length : 0;
        });
        if (anzahl > 0) aus[spiel.id] = anzahl;
      } catch (_) {
        // Unlesbar - darum kuemmert sich [load] beim Oeffnen des Spiels
      }
    }
    return aus;
  }

  /// Der gespeicherte Rohtext, unveraendert. Grundlage der Sicherungsdatei:
  /// So kann die Sicherung gar nicht vom tatsaechlich Gespeicherten abweichen.
  static Future<String?> exportRaw({Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(spiel));
  }

  /// Spielt einen gesicherten Zustand ein und legt den bisherigen zur Seite.
  ///
  /// Streng: Eine leere oder halbe Datei wird abgelehnt. [parse] allein wuerde
  /// `{}` als gueltigen leeren Zustand durchwinken - und damit die Sammlung loeschen.
  /// Auch die Sicherung eines anderen Spiels wird abgelehnt.
  static Future<bool> importRaw(String json, {Spiel spiel = Spiel.onePiece}) async {
    if (spielVon(json) != spiel.id) return false;
    final geprueft = parse(json);
    if (geprueft == null || !geprueft.hatInhalt) return false;

    final prefs = await SharedPreferences.getInstance();
    final bisher = prefs.getString(_key(spiel));
    if (bisher != null) {
      await prefs.setString(_backupKey(spiel), bisher);
      await prefs.setInt(_backupAtKey(spiel), DateTime.now().millisecondsSinceEpoch);
    }
    await prefs.setString(_key(spiel), encode(geprueft, spiel: spiel));
    return true;
  }

  /// Sichert den aktuellen Stand, bevor ein Import ihn veraendert.
  static Future<void> backupNow({Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();
    final bisher = prefs.getString(_key(spiel));
    if (bisher == null) return;
    await prefs.setString(_backupKey(spiel), bisher);
    await prefs.setInt(_backupAtKey(spiel), DateTime.now().millisecondsSinceEpoch);
  }

  /// Zeitpunkt der letzten Sicherung, oder null wenn es keine gibt.
  static Future<DateTime?> backupTime({Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();
    final millis = prefs.getInt(_backupAtKey(spiel));
    if (millis == null || prefs.getString(_backupKey(spiel)) == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  /// Macht den letzten Import rueckgaengig.
  static Future<bool> restoreBackup({Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();
    final sicherung = prefs.getString(_backupKey(spiel));
    if (sicherung == null) return false;
    await prefs.setString(_key(spiel), sicherung);
    await prefs.remove(_backupKey(spiel));
    await prefs.remove(_backupAtKey(spiel));
    return true;
  }

  static Future<void> discardBackup({Spiel spiel = Spiel.onePiece}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_backupKey(spiel));
    await prefs.remove(_backupAtKey(spiel));
  }
}
