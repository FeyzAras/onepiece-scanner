import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'angaben.dart';
import 'angaben_blatt.dart';
import 'anzahl_regler.dart';
import 'app_update.dart';
import 'ausgaben_wahl.dart';
import 'card_matcher.dart';
import 'card_model.dart';
import 'card_versions.dart';
import 'collection_export.dart';
import 'collection_import.dart';
import 'collection_store.dart';
import 'collection_view.dart';
import 'deck_model.dart';
import 'decks_view.dart';
import 'druck_karte.dart';
import 'geloescht.dart';
import 'geloescht_view.dart';
import 'import_view.dart';
import 'karten_details.dart';
import 'karten_suche.dart';
import 'karten_view.dart';
import 'meta_model.dart';
import 'my_decks.dart';
import 'my_decks_view.dart';
import 'netz_datei.dart';
import 'ordner_logik.dart';
import 'overview_view.dart';
import 'preis_aenderungen_view.dart';
import 'preis_alarm.dart';
import 'price_history.dart';
import 'price_store.dart';
import 'quellen_view.dart';
import 'scanner_view.dart';
import 'set_progress.dart';
import 'sicherung.dart';
import 'sicherung_view.dart';
import 'spiel.dart';
import 'spiel_daten.dart';
import 'spiel_deck_teile.dart';
import 'spiel_decks_view.dart';
import 'spiel_einrichtung.dart';
import 'spiel_matcher.dart';
import 'spiel_meta.dart';
import 'tauschliste_view.dart';
import 'update_view.dart';
import 'widgets.dart';
import 'wishlist.dart';
import 'zielpreis.dart';

/// Ein geoeffnetes Spiel: Scanner, Sammlung, Karten, Uebersicht und Decks.
///
/// One Piece bringt Katalog und Decklisten in der App mit. Die anderen Spiele laden ihre Daten
/// beim ersten Oeffnen ([SpielLager]) und haben einen [SpielKatalog]; daran unterscheidet
/// diese Seite die beiden Wege.
class HomePage extends StatefulWidget {
  final Spiel spiel;

  /// Version und Update-Hinweis der App. Null = ohne (Tests).
  final AppUpdate? update;

  /// Automatische Sicherung aller Spiele. Null = ohne (Tests).
  final AutoSicherung? sicherung;

  /// Gleich die Preisaenderungen oeffnen - nach dem Antippen einer Mitteilung.
  final bool preiseZeigen;

  /// Woher die Daten kommen. Null = der uebliche Ort. Nur fuer Tests.
  final SpielLager? lager;

  const HomePage({
    super.key,
    this.spiel = Spiel.onePiece,
    this.update,
    this.sicherung,
    this.preiseZeigen = false,
    this.lager,
  });

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  /// Offener Reiter. Es geht mit der Sammlung los - die Kamera startet erst mit "Scannen".
  int _tab = 1;

  Spiel get spiel => widget.spiel;

  /// Daten der Spiele ausser One Piece. Null bei One Piece.
  late final SpielLager? _lager = spiel.istOnePiece ? null : (widget.lager ?? SpielLager(spiel));
  SpielKatalog? _katalog;
  SpielMeta? _spielMeta;
  List<Precon>? _precons;

  /// Fortschritt des ersten Downloads und warum er scheiterte.
  ({int geladen, int gesamt})? _ladeStand;
  String? _ladeFehler;

  /// Neue Karten als Foil bzw. Reverse Holo aufnehmen (Schalter im Scanner).
  bool _alsFoil = false;

  /// Sprache und Zustand fuer neue Karten, im Scanner einzustellen.
  Angaben _vorgabe = Angaben.leer;

  CardMatcher? _matcher;
  final List<CollectionEntry> _collection = [];
  List<ScanFolder> _folders = const [];
  String _activeFolderId = CollectionStore.defaultFolderId;

  /// Vom Nutzer gewaehlte Cardmarket-Version je Karten-ID: die Produktnummer.
  final Map<String, int> _versionWahl = {};

  /// Wahl im alten Format (Listenplatz, bis v0.12), bis sie uebersetzt ist.
  Map<String, int> _alteWahl = const {};

  /// Alle Cardmarket-Versionen je Kartennummer, mit Ausgabe und Preis.
  VersionsDaten? _versionen;
  final VersionStore _versionStore = VersionStore();
  final PriceStore _preisStore = PriceStore();

  /// Gespeicherte Scans, zu denen der mitgelieferte Katalog keine Karte kennt.
  ///
  /// Sie werden nicht angezeigt, aber unveraendert weitergeschrieben. Sonst wuerde
  /// ein App-Update, das eine Karten-ID aendert, die betroffenen Karten beim naechsten
  /// Speichern endgueltig loeschen - unbemerkt.
  List<StoredScan> _unresolvedScans = const [];

  /// Eintraege, die sich gar nicht lesen liessen. Ebenfalls nur durchreichen.
  List<Map<String, dynamic>> _unreadableScans = const [];

  /// true, wenn die gespeicherte Sammlung nicht gelesen werden konnte. Der Rohtext
  /// liegt dann gesichert vor.
  bool _loadFailed = false;

  /// Tagesaktuelle Preise aus dem Repository. Null, solange nichts geladen wurde -
  /// dann gelten die im Katalog mitgelieferten Preise.
  LivePrices? _livePrices;

  DeckData? _decks;
  bool _decksLoading = true;

  /// Ranglisten nach Siegquote (Limitless).
  MetaDaten? _meta;
  final MetaStore _metaStore = MetaStore();
  final DeckStore _deckStore = DeckStore();

  /// Verlauf der entfernten Karten. Gespeichert wird er mit der Sammlung.
  final GeloeschteKarten _geloescht = GeloeschteKarten();

  /// Zuletzt gescannte Karte, ihr Ordner und seit wann - fuer die Leiste im Scanner.
  ({OpCard card, String folderId, DateTime seit})? _zuletzt;

  /// Set-Namen aus assets/sets.json, z.B. OP01 -> "Romance Dawn".
  Map<String, SetInfo> _setInfos = const {};

  /// Ein gemeinsamer Speicher fuer die Preisverlaeufe - Uebersicht und Kartendetails
  /// teilen sich, was einmal geladen ist.
  late final HistoryStore _historyStore = _lager?.historie ?? HistoryStore();

  /// Gesuchte Karten. Speichert bei jeder echten Aenderung mit der Sammlung zusammen.
  late final Wunschliste _wunschliste = Wunschliste(onAenderung: _persist);

  /// Zielpreise einzelner Karten. Sie laufen auch bei ausgeschaltetem Preisalarm.
  late final Zielpreise _zielpreise = Zielpreise(onAenderung: () {
    if (mounted) setState(() {});
    unawaited(_persist());
    unawaited(_beobachtungUndPlan());
  });

  /// Selbst gebaute Decks - ebenso.
  late final MeineDecks _meineDecks = MeineDecks(onAenderung: _persist);

  /// Erfuellt, sobald die Sammlung zum ersten Mal gelesen ist.
  final Completer<void> _sammlungGeladen = Completer<void>();

  /// Bei der Rueckkehr in die App: neue Meldungen des Preisalarms zaehlen.
  late final AppLifecycleListener _lebenszyklus;

  @override
  void initState() {
    super.initState();
    _lebenszyklus = AppLifecycleListener(onResume: () => unawaited(_meldungenZaehlen()));
    widget.update?.addListener(_updateVonSelbst);
    // Oeffnet sich das Spiel gleich beim Start, kann die Antwort schon da sein
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateVonSelbst());
    unawaited(spiel.istOnePiece ? _load() : _ladeSpiel());
    unawaited(_alarmVorbereiten());
    unawaited(AngabenVorgabe.laden(spiel).then((a) {
      if (mounted && a != Angaben.leer) setState(() => _vorgabe = a);
    }));
  }

  @override
  void dispose() {
    widget.update?.removeListener(_updateVonSelbst);
    _lebenszyklus.dispose();
    if (_beobachtungTimer?.isActive ?? false) {
      // Zurueck zur Spielauswahl, bevor die Wartezeit um war - dann jetzt gleich
      _beobachtungTimer!.cancel();
      unawaited(_beobachtungSchreiben());
    }
    _stand.dispose();
    super.dispose();
  }

  /// Zaehlt jede Aenderung - fuer Seiten, die ueber dieser liegen und mitziehen muessen.
  final ValueNotifier<int> _stand = ValueNotifier(0);

  /// Jede Aenderung laeuft ueber setState - danach stimmt der gezaehlte Besitz nicht mehr.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _besitzJeMotivCache = null;
    _stand.value++;
  }

  // ------------------------------------------------------------------- Preisalarm

  late final PreisAlarmDateien _alarmDateien = PreisAlarmDateien.fuer(spiel);
  PreisAlarmEinstellungen _alarm = const PreisAlarmEinstellungen();
  Timer? _beobachtungTimer;
  int _neueMeldungen = 0;
  bool _preisSeiteOffen = false;

  Future<void> _alarmVorbereiten() async {
    await _sammlungGeladen.future;
    try {
      final e = await _alarmDateien.einstellungen();
      if (!mounted) return;
      setState(() => _alarm = e);
      if (_wirdGeprueft) {
        // Neu einplanen - nach einem App-Update oder wenn Android den Auftrag verworfen hat.
        // Ein laufender Auftrag bleibt unberuehrt (KEEP).
        await PreisAlarmKanal.planen(true);
        _beobachtungVormerken();
      } else if (await _alarmDateien.beobachtetZiele()) {
        await _beobachtungUndPlan();
      }
    } catch (_) {
      // Ohne lesbare Einstellungen bleibt der Alarm aus
    }
    await _meldungenZaehlen();
    if (widget.preiseZeigen) await preisaenderungenOeffnen();
  }

  Future<void> _meldungenZaehlen() async {
    try {
      final neu = PreisAlarmDateien.neue(await _alarmDateien.meldungen(), await _alarmDateien.gesehen());
      if (mounted && neu != _neueMeldungen) setState(() => _neueMeldungen = neu);
    } catch (_) {
      // Zaehler bleibt, wie er ist
    }
  }

  /// Hat die Hintergrundpruefung in diesem Spiel etwas zu tun?
  bool get _wirdGeprueft => _alarm.an || !_zielpreise.leer;

  /// Schreibt die Karten fuer die Hintergrundpruefung - gesammelt, nicht nach jedem Scan.
  void _beobachtungVormerken() {
    if (!_wirdGeprueft) return;
    _beobachtungTimer?.cancel();
    _beobachtungTimer = Timer(const Duration(seconds: 2), () => unawaited(_beobachtungSchreiben()));
  }

  Future<void> _beobachtungSchreiben() async {
    try {
      await _alarmDateien.beobachtungSchreiben(
        _alarm,
        PreisAlarmDateien.beobachtungAus(
          _collection,
          _versionWahl,
          ziele: _zielpreise.eintraege,
          karteVon: (id) => _matcher?.byId(id),
        ),
      );
    } catch (_) {
      // Beim naechsten Speichern erneut
    }
  }

  /// Sofort schreiben und die Pruefung ein- oder ausplanen. Auch, wenn nichts mehr zu pruefen
  /// ist: Die Pruefung liest die Datei bei jedem Lauf.
  Future<void> _beobachtungUndPlan() async {
    _beobachtungTimer?.cancel();
    await _beobachtungSchreiben();
    await PreisAlarmKanal.planen(_wirdGeprueft);
  }

  /// Vergleichsstand beim Einschalten: die Preise von heute, genau wie die App sie zeigt.
  /// Ohne Tagespreise legt die erste Pruefung den Stand selbst fest.
  Future<void> _standSetzen() async {
    final live = _livePrices;
    if (live == null) return;
    final preise = <String, int>{};
    final wahl = <String, int>{};
    for (final e in _collection) {
      final card = e.card;
      if (preise.containsKey(card.id)) continue;
      final w = _versionWahl[card.id];
      final preis = (w == null ? null : _versionen?.produkt(card.baseId, w)?.preis) ?? live.byCardId[card.id];
      if (preis == null || preis <= 0) continue;
      preise[card.id] = (preis * 100).round();
      if (w != null) wahl[card.id] = w;
    }
    await _alarmDateien.standSchreiben(live.asOf, preise, wahl: wahl);
  }

  Future<void> _alarmAendern(PreisAlarmEinstellungen neu) async {
    final warAn = _alarm.an;
    setState(() => _alarm = neu);
    if (neu.an && !warAn) await _standSetzen();
    await _beobachtungUndPlan();
  }

  Future<void> preisaenderungenOeffnen() async {
    if (_preisSeiteOffen || !mounted || _matcher == null) return;
    _preisSeiteOffen = true;
    if (_tab != 1) setState(() => _tab = 1);
    try {
      await PreisAenderungenSeite.oeffnen(
        context,
        PreisAenderungenSeite(
          spiel: spiel,
          sammlung: List.of(_collection),
          historyStore: _historyStore,
          wahlVon: (k) => _versionWahl[k.id],
          versionenVon: _versionenVon,
          umgebung: _kartenUmgebung(),
          alarm: _alarm,
          onAlarmAendern: _alarmAendern,
          dateien: _alarmDateien,
          zielpreise: _zielpreise,
          karteVon: (id) => _matcher?.byId(id),
        ),
      );
    } finally {
      _preisSeiteOffen = false;
    }
    await _meldungenZaehlen();
  }

  // ------------------------------------------------------------------- Reiter "Karten"

  /// Exemplare je Motiv (Karten-ID). Wird nach jeder Aenderung neu gezaehlt.
  Map<String, int>? _besitzJeMotivCache;

  Map<String, int> get _besitzJeMotiv {
    final schonDa = _besitzJeMotivCache;
    if (schonDa != null) return schonDa;
    final zaehler = <String, int>{};
    for (final e in _collection) {
      zaehler[e.card.id] = (zaehler[e.card.id] ?? 0) + 1;
    }
    return _besitzJeMotivCache = zaehler;
  }

  /// Aendert sich mit Sammlung, Preisen und Versionswahl - der Reiter rechnet dann neu.
  int get _datenStand => Object.hash(
        Object.hashAllUnordered(_collection.map((e) => e.card.id)),
        identityHashCode(_livePrices),
        identityHashCode(_versionen),
        Object.hashAllUnordered(_versionWahl.entries.map((e) => Object.hash(e.key, e.value))),
        identityHashCode(_matcher),
      );

  KartenUmgebung _kartenUmgebung() => KartenUmgebung(
        spiel: spiel,
        sucheNach: switch (_katalog) {
          null => null,
          final katalog => (anfrage) {
              final passt = katalog.pruefer(anfrage);
              return (k) => passt(k as DruckKarte);
            },
        },
        katalog: _matcher?.cards ?? const [],
        motiveVon: (k) => _matcher?.variantsOf(k) ?? [k],
        preisVon: _priceOf,
        versionenVon: _versionenVon,
        besitzVon: (k) => _besitzJeMotiv[k.id] ?? 0,
        wahlVon: (k) => _versionWahl[k.id],
        historyStore: _historyStore,
        wunschliste: _wunschliste,
        zielpreise: _zielpreise,
        setInfos: _setInfos,
        preisStand: _priceAsOf,
        stand: _datenStand,
        hinzufuegen: _matcher == null ? null : _ausKatalogHinzufuegen,
      );

  /// Aus den Kartendetails des Reiters "Karten": Anzahl und Ordner waehlen, dann aufnehmen.
  Future<void> _ausKatalogHinzufuegen(OpCard karte) async {
    final wahl = await anzahlUndOrdnerWaehlen(context, karte: karte, ordner: _folders, vorschlag: _activeFolderId);
    if (wahl == null || !mounted) return;
    _karteHinzufuegen(karte, wahl.anzahl, wahl.ordner);
  }

  // ------------------------------------------------------------------- Update

  /// Nach dem Oeffnen der App: das Update-Blatt - nicht beim Scannen und nicht ueber einer anderen
  /// Seite. Dann bleibt es beim schmalen Hinweis.
  void _updateVonSelbst() {
    final update = widget.update;
    if (!mounted || update == null || !update.darfAufgehen || _tab == 0) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) unawaited(_updateAnsehen());
  }

  Future<void> _updateAnsehen() async =>
      widget.update?.zeigen(context, vorInstallation: _persist, sicherungAnbieten: _sicherungTeilen);

  Future<void> _updateSuchen() async => widget.update?.suchen(
        context,
        melden: _melden,
        vorInstallation: _persist,
        sicherungAnbieten: _sicherungTeilen,
      );

  /// Sichert die vollstaendige Sammlung - auch aus dem Update-Dialog heraus, falls
  /// Android das Update ablehnt.
  Future<void> _sicherungTeilen() async {
    try {
      await CollectionExport.share(
        entries: _collection,
        priceOf: _priceOf,
        choiceOf: (card) => _versionWahl[card.id],
        folderName: (id) => _folders
            .firstWhere((f) => f.id == id, orElse: () => const ScanFolder(id: '', name: '—'))
            .name,
        priceAsOf: _priceAsOf,
        spiel: spiel,
      );
    } catch (e) {
      _melden('Sicherung fehlgeschlagen: $e');
    }
  }

  Future<void> _load() async {
    // Der Katalog aendert sich im Betrieb nicht - nach dem Wiederherstellen einer Sicherung
    // muss nur die Sammlung neu gelesen werden
    final matcher = _matcher ?? await NetzDatei.ausAsset('assets/cards.json', CardMatcher.ausJson);
    if (matcher == null) throw StateError('assets/cards.json ist unlesbar');
    try {
      _setInfos = SetInfo.parseAll(await rootBundle.loadString('assets/sets.json'));
    } catch (_) {
      // Ohne Namen zeigt die Uebersicht die Set-Codes - kein Grund zum Abbruch
    }

    final state = await _sammlungLaden(matcher);
    if (state == null) return;

    // Neben den Preisen, nicht danach: Bei schlechtem Empfang warten die bis zu einer Minute auf
    // ihren Abruf - so lange stuende im Deck-Reiter ein Ladekreis, obwohl alles schon da ist
    final decks = _loadDecks();
    unawaited(PriceStore.altenZwischenspeicherLeeren());
    await _loadPrices();
    await _loadVersionen();
    _alteWahlUebersetzen(state.legacyPriceAmounts, matcher);
    await decks;
  }

  /// Liest die gespeicherte Sammlung und loest sie gegen den Katalog auf. Null, wenn die Seite
  /// inzwischen geschlossen wurde.
  Future<CollectionState?> _sammlungLaden(CardMatcher matcher) async {
    final state = await CollectionStore.load(spiel: spiel);
    final restored = <CollectionEntry>[];
    final unresolved = <StoredScan>[];
    for (final s in state.scans) {
      final card = matcher.byId(s.cardId);
      if (card != null) {
        restored.add(CollectionEntry.ausScan(card, s));
      } else {
        // Katalog kennt diese ID nicht (mehr). Aufbewahren statt verwerfen.
        unresolved.add(s);
      }
    }

    if (!mounted) return null;
    setState(() {
      _matcher = matcher;
      _folders = state.folders;
      _activeFolderId = state.activeFolderId;
      _unresolvedScans = unresolved;
      _unreadableScans = state.unreadableScans;
      _loadFailed = state.loadFailed;
      _versionWahl
        ..clear()
        ..addAll(state.versionChoice);
      _alteWahl = state.priceChoice;
      _collection
        ..clear()
        ..addAll(restored);
    });
    if (!_sammlungGeladen.isCompleted) _sammlungGeladen.complete();
    // Nach der Sammlung und ohne Speichervorgang - laden ist keine Aenderung
    _wunschliste.laden(state.wishlist);
    _zielpreise.laden(state.ziele);
    _meineDecks.laden(state.myDecks);
    _geloescht.laden(state.deleted);
    return state;
  }

  Future<void> _sicherungOeffnen() => SicherungSeite.oeffnen(
        context,
        sicherung: widget.sicherung!,
        onZurueckgeholt: (s) async {
          if (s == spiel) await _sammlungNeuLaden();
        },
      );

  /// Nach dem Wiederherstellen einer Sicherung.
  Future<void> _sammlungNeuLaden() async {
    final matcher = _matcher;
    if (spiel.istOnePiece || matcher == null) {
      await _load();
    } else {
      await _sammlungLaden(matcher);
    }
    // Andere Karten, andere Zielpreise - die Pruefung soll nicht die alten weiterverfolgen
    if (mounted) await _beobachtungUndPlan();
  }

  // ------------------------------------------------------------------- Laden der anderen Spiele

  /// Oeffnet Magic, Pokémon, Lorcana oder Fusion World: Beim ersten Mal werden die Karten
  /// geladen, danach liegen sie auf dem Geraet und der Abgleich laeuft im Hintergrund.
  Future<void> _ladeSpiel({bool vonVorn = false}) async {
    final lager = _lager!;
    setState(() {
      _ladeFehler = null;
      _ladeStand = null;
    });
    if (vonVorn) await lager.verwerfen();
    final erstesMal = !await lager.hatKatalog();
    if (erstesMal) {
      final ergebnis = await lager.abgleichen(fortschritt: (geladen, gesamt) {
        if (mounted) setState(() => _ladeStand = (geladen: geladen, gesamt: gesamt));
      });
      if (!mounted) return;
      if (!await lager.hatKatalog()) {
        if (mounted) setState(() => _ladeFehler = ergebnis.fehler ?? 'Die Karten sind gerade nicht erreichbar.');
        return;
      }
      if (mounted) setState(() => _ladeStand = null);
    }
    final katalog = await lager.katalog();
    if (!mounted) return;
    if (katalog == null) {
      setState(() => _ladeFehler = 'Die gespeicherten Karten sind nicht lesbar. „Erneut versuchen" lädt sie neu. '
          'Deine Sammlung bleibt davon unberührt.');
      return;
    }
    _setInfos = SetInfo.ausKatalog(katalog);
    _katalog = katalog;
    if (await _sammlungLaden(SpielMatcher(katalog)) == null) return;
    await _dateienLesen(const {SpielDatei.preise, SpielDatei.versionen, SpielDatei.meta, SpielDatei.precons});
    if (erstesMal) {
      if (mounted) setState(() => _decksLoading = false);
    } else {
      await _abgleichen();
    }
  }

  /// Fragt nach neuen Daten und uebernimmt, was sich geaendert hat.
  Future<void> _abgleichen() async {
    if (mounted) setState(() => _decksLoading = true);
    final ergebnis = await _lager!.abgleichen();
    if (!mounted) return;
    await _dateienLesen(ergebnis.neu);
    if (!mounted) return;
    setState(() => _decksLoading = false);
    // Neue Karten nur, wenn gerade nichts darueber offen ist: Ein offener Deck-Editor haelt
    // noch die alten. Sonst gelten sie beim naechsten Oeffnen des Spiels.
    if (ergebnis.neu.contains(SpielDatei.katalog) && (ModalRoute.of(context)?.isCurrent ?? true)) {
      final neu = await _lager.katalog();
      if (neu != null && mounted) _katalogWechseln(neu);
    }
  }

  Future<void> _dateienLesen(Set<SpielDatei> dateien) async {
    final lager = _lager!;
    final (preise, versionen, meta, precons) = await (
      dateien.contains(SpielDatei.preise) ? lager.preise() : Future<LivePrices?>.value(),
      dateien.contains(SpielDatei.versionen) ? lager.versionen() : Future<VersionsDaten?>.value(),
      dateien.contains(SpielDatei.meta) ? lager.meta() : Future<SpielMeta?>.value(),
      dateien.contains(SpielDatei.precons) ? lager.precons() : Future<List<Precon>?>.value(),
    ).wait;
    if (!mounted || (preise ?? versionen ?? meta ?? precons) == null) return;
    setState(() {
      _livePrices = preise ?? _livePrices;
      _versionen = versionen ?? _versionen;
      _spielMeta = meta ?? _spielMeta;
      _precons = precons ?? _precons;
    });
  }

  /// Tauscht den Katalog bei offenem Spiel aus. Die Karten der Sammlung zeigen auf Objekte des
  /// alten Katalogs und werden ueber ihre ID neu gesucht.
  void _katalogWechseln(SpielKatalog neu) {
    final matcher = SpielMatcher(neu);
    final bekannt = <CollectionEntry>[], unbekannt = <StoredScan>[];
    for (final s in [..._collection.map((e) => e.toStored()), ..._unresolvedScans]) {
      final card = matcher.byId(s.cardId);
      card == null ? unbekannt.add(s) : bekannt.add(CollectionEntry.ausScan(card, s));
    }
    // Zuvor unbekannte Karten stehen hinten - wieder nach Zeit ordnen, neueste zuerst
    if (unbekannt.length != _unresolvedScans.length) bekannt.sort((a, b) => b.at.compareTo(a.at));
    setState(() {
      _katalog = neu;
      _matcher = matcher;
      _setInfos = SetInfo.ausKatalog(neu);
      _collection
        ..clear()
        ..addAll(bekannt);
      _unresolvedScans = unbekannt;
      _zuletzt = null;
    });
  }

  /// Versionen: zuerst der vorhandene Stand (zuletzt geladen oder mitgeliefert), dann im
  /// Hintergrund der frische. Ohne Netz bleibt die App sofort benutzbar.
  Future<void> _loadVersionen() async {
    final vorhanden = await _versionStore.vorhanden();
    if (mounted && vorhanden != null) setState(() => _versionen = vorhanden);
    unawaited(_versionStore.abrufen().then((frisch) {
      if (mounted && frisch != null) setState(() => _versionen = frisch);
    }));
  }

  Future<void> _loadPrices() async {
    final cached = await _preisStore.vorhanden();
    if (mounted && cached != null) setState(() => _livePrices = cached);
    final remote = await _preisStore.abrufen();
    if (mounted && remote != null) setState(() => _livePrices = remote);
  }

  /// Uebersetzt fruehere Preiswahlen einmalig in Produktnummern.
  ///
  /// Bis v0.12 war die Wahl ein Platz in der aufsteigend sortierten Preisliste - der zeigte
  /// auf eine andere Version, sobald sich zwei Versionen im Preis ueberholten. Ganz alte
  /// Fassungen speicherten sogar einen Betrag. Beides wird hier zur Produktnummer.
  void _alteWahlUebersetzen(Map<String, double> betraege, CardMatcher matcher) {
    final versionen = _versionen;
    if (versionen == null || (_alteWahl.isEmpty && betraege.isEmpty)) return;
    _alteWahl.forEach((cardId, platz) {
      final card = matcher.byId(cardId);
      if (card == null || _versionWahl.containsKey(cardId)) return;
      final produkt = produktZumAltenPlatz(versionen.von(card.baseId), platz);
      if (produkt != null) _versionWahl[cardId] = produkt;
    });
    betraege.forEach((cardId, betrag) {
      final card = matcher.byId(cardId);
      if (card == null || _versionWahl.containsKey(cardId)) return;
      final produkt = produktZumAltenBetrag(versionen.von(card.baseId), betrag);
      if (produkt != null) _versionWahl[cardId] = produkt;
    });
    setState(() => _alteWahl = const {});
    _persist();
  }

  Future<void> _loadDecks() async {
    if (mounted) setState(() => _decksLoading = true);
    // Erst der Stand ohne Netz (nur beim Start), dann frisch. Die Ranglisten sind klein und
    // kommen zuerst - die Tierlist steht dann schon, waehrend die Decklisten noch laden.
    if (_meta == null) {
      final meta = await _metaStore.vorhanden();
      if (mounted && meta != null) setState(() => _meta = meta);
    }
    if (_decks == null) {
      final decks = await _deckStore.vorhanden();
      if (mounted && decks != null) setState(() => _decks = decks);
    }
    final (meta, decks) = await (_metaStore.abrufen(), _deckStore.abrufen()).wait;
    if (!mounted) return;
    setState(() {
      if (meta != null) _meta = meta;
      if (decks != null) _decks = decks;
      _decksLoading = false;
    });
  }

  Future<void> _persist() async {
    // Vor dem Laden waere der Stand leer - und wuerde die gespeicherte Sammlung ueberschreiben
    if (!_sammlungGeladen.isCompleted) return;
    await CollectionStore.save(spiel: spiel, CollectionState(
      folders: _folders,
      activeFolderId: _activeFolderId,
      // Die nicht aufloesbaren Eintraege muessen mit, sonst loescht sie der
      // naechste Speichervorgang endgueltig.
      scans: [..._collection.map((e) => e.toStored()), ..._unresolvedScans],
      versionChoice: _versionWahl,
      priceChoice: _alteWahl,
      unreadableScans: _unreadableScans,
      wishlist: _wunschliste.eintraege,
      myDecks: _meineDecks.decks,
      deleted: _geloescht.karten,
      ziele: _zielpreise.eintraege,
    ));
    // Der Preisalarm soll dieselben Karten pruefen, die hier liegen
    _beobachtungVormerken();
  }

  /// Alle Cardmarket-Versionen dieser Kartennummer, guenstigste zuerst.
  List<KartenVersion> _versionenVon(OpCard card) => _versionen?.von(card.baseId) ?? const [];

  /// Geltender Einzelpreis, in dieser Reihenfolge:
  /// vom Nutzer gewaehlte Version -> tagesaktueller Preis -> Preis aus dem Katalog.
  double _priceOf(OpCard card) {
    final wahl = _versionWahl[card.id];
    if (wahl != null) {
      final version = _versionen?.produkt(card.baseId, wahl);
      if (version != null) return version.preis;
    }
    return _livePrices?.byCardId[card.id] ?? card.price?.amount ?? 0;
  }

  /// Stand der geltenden Preisdaten.
  String get _priceAsOf => _livePrices?.asOf ?? '';

  /// Merkt sich eine Version fuer diese Karte - oder bei null wieder die automatische.
  void _waehleVersion(OpCard card, KartenVersion? version) {
    setState(() {
      if (version == null) {
        _versionWahl.remove(card.id);
      } else {
        _versionWahl[card.id] = version.idProduct;
      }
    });
    _persist();
    _zielpreise.neuerBezug(card.id, _priceOf(card));
    _melden(version == null
        ? '${card.name}: Preis wieder automatisch'
        : '${card.name}: ${version.ausgabe} · ${formatEuro(version.preis)}');
  }

  ScanFolder get _activeFolder => _folders.firstWhere(
        (f) => f.id == _activeFolderId,
        orElse: () => const ScanFolder(
          id: CollectionStore.defaultFolderId,
          name: CollectionStore.defaultFolderName,
        ),
      );

  void _onScanned(MatchResult result) {
    var card = result.card;
    // Glanz erkennt die Kamera nicht - den Schalter setzt der Nutzer
    if (_alsFoil && card is DruckKarte) card = _katalog?.foilVon(card) ?? card;
    final jetzt = DateTime.now();
    final angaben = _vorgabe.gelesen(result.sprache, sicher: result.spracheSicher).fuerNeue(card);
    setState(() {
      _collection.insert(
          0, CollectionEntry(card: card, folderId: _activeFolderId, how: result.how, at: jetzt, angaben: angaben));
      _zuletzt = (card: card, folderId: _activeFolderId, seit: jetzt);
    });
    _persist();
    _vonWunschlisteStreichen(card);
  }

  /// Gesuchte Karte gefunden? Dann von der Wunschliste streichen.
  void _vonWunschlisteStreichen(OpCard card) {
    final gestrichen = _wunschliste.abhaken(card);
    if (gestrichen == null) {
      _andereAusgabeGesucht(card);
      return;
    }
    final rest = _wunschliste.anzahl(gestrichen);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('★ Von der Wunschliste: ${card.name}'
          '${rest > 0 ? ' — noch $rest gesucht' : ''}'),
      duration: const Duration(seconds: 3),
    ));
  }

  /// Dieselbe Karte steht in einer anderen Ausgabe auf der Wunschliste. Fuers Deck reicht jede,
  /// fuers Set nicht - das weiss nur der Nutzer.
  void _andereAusgabeGesucht(OpCard card) {
    final katalog = _katalog;
    if (katalog == null || !spiel.vieleAusgaben) return;
    final gesucht = _wunschliste.eintraege.keys.where((id) => katalog.karte(id)?.gruppe == card.gruppe).firstOrNull;
    if (gesucht == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${card.name} steht als ${katalog.karte(gesucht)!.set.name} auf deiner Wunschliste. Zählt diese Ausgabe?'),
      duration: const Duration(seconds: 6),
      persist: false,
      action: SnackBarAction(
        label: 'Streichen',
        onPressed: () => _wunschliste.setzen(gesucht, _wunschliste.anzahl(gesucht) - 1),
      ),
    ));
  }

  /// Plus im Scanner und im Kartenblatt: ein weiteres Exemplar derselben Karte, in Sprache und
  /// Zustand wie das neueste, das schon da ist.
  void _einsDazu(OpCard card, String folderId) {
    final gleiche = _collection.where((e) => e.card.id == card.id);
    final vorlage = gleiche.where((e) => e.liegtIn(folderId)).firstOrNull ?? gleiche.firstOrNull;
    final angaben = vorlage == null ? _vorgabe.fuerNeue(card) : vorlage.angaben.mitTausch(false);
    setState(() => _collection.insert(
        0, CollectionEntry(card: card, folderId: folderId, how: 'manual', at: DateTime.now(), angaben: angaben)));
    _persist();
    _vonWunschlisteStreichen(card);
  }

  /// Exemplare der zuletzt gescannten Karte in ihrem Ordner, neueste zuerst.
  List<CollectionEntry> get _zuletztExemplare {
    final z = _zuletzt;
    if (z == null) return const [];
    return _collection.where((e) => e.card.id == z.card.id && e.liegtIn(z.folderId)).toList();
  }

  Widget? _zuletztLeiste() {
    final z = _zuletzt;
    final exemplare = _zuletztExemplare;
    if (z == null || exemplare.isEmpty) return null;
    return ZuletztGescannt(
      karte: z.card,
      anzahl: exemplare.length,
      angaben: exemplare.first.angaben,
      onAngaben: () => unawaited(_zuletztAngabenWaehlen()),
      onPlus: () => _einsDazu(z.card, z.folderId),
      // Solange noch eine da ist, reicht das Plus daneben als "Rückgängig"
      onMinus: () => _entfernen([exemplare.first], ausOrdner: z.folderId, melden: exemplare.length == 1),
      onSchliessen: () => setState(() => _zuletzt = null),
      onAusgabe: switch (z.card) {
        final DruckKarte k when spiel.vieleAusgaben && (k.karte.drucke.length > 1 || k.fassungen == 3) =>
          () => unawaited(_zuletztAusgabeWaehlen(k)),
        _ => null,
      },
    );
  }

  /// Der Scanner kennt die Karte, aber nicht immer die Ausgabe - hier laesst sie sich
  /// berichtigen. Umgestellt wird, was seit diesem Scan dazukam, aeltere Exemplare nicht.
  Future<void> _zuletztAusgabeWaehlen(DruckKarte karte) async {
    final neu = await AusgabenWahl.zeigen(
      context,
      karte: karte,
      preisVon: _priceOf,
      besitzVon: (k) => _besitzJeMotiv[k.id] ?? 0,
      foilVon: (d) => _katalog?.foilVon(d),
    );
    final z = _zuletzt;
    if (neu == null || neu.id == karte.id || z == null || !mounted) return;
    // Hinweise zur falschen Ausgabe sind damit hinfaellig
    ScaffoldMessenger.of(context).clearSnackBars();
    _switchArtwork(_zuletztExemplare.where((e) => !e.at.isBefore(z.seit)).toList(), neu);
    setState(() => _zuletzt = (card: neu, folderId: z.folderId, seit: z.seit));
    // Beim Scan war die Ausgabe noch falsch - erst jetzt steht fest, ob sie gesucht wurde
    if (_wunschliste.anzahl(neu.id) > 0) _vonWunschlisteStreichen(neu);
  }

  /// Sprache und Zustand der zuletzt gescannten Karte - fuer alle, die seit dem Scan dazukamen.
  Future<void> _zuletztAngabenWaehlen() async {
    final z = _zuletzt;
    if (z == null) return;
    final neue = _zuletztExemplare.where((e) => !e.at.isBefore(z.seit)).toList();
    final betroffen = neue.isEmpty ? _zuletztExemplare.take(1).toList() : neue;
    if (betroffen.isEmpty) return;
    final e = await AngabenBlatt.zeigen(
      context,
      spiel: spiel,
      titel: z.card.name,
      bisher: [for (final x in betroffen) x.angaben],
    );
    if (e == null || !mounted) return;
    _angabenAendern({for (final x in betroffen) x: e.aenderung.auf(x.angaben)});
  }

  /// Sprache und Zustand fuer alles, was ab jetzt dazukommt.
  Future<void> _vorgabeWaehlen() async {
    final e = await AngabenBlatt.zeigen(
      context,
      spiel: spiel,
      titel: 'Neue Karten',
      hinweis: 'Gilt für alles, was du scannst oder von Hand hinzufügst, bis du es änderst.'
          '${spiel.vieleAusgaben ? ' Kann der Scanner die Sprache auf der Karte lesen, gilt die.' : ''}',
      bisher: [_vorgabe],
    );
    if (e == null || !mounted) return;
    setState(() => _vorgabe = e.aenderung.auf(_vorgabe));
    unawaited(AngabenVorgabe.speichern(spiel, _vorgabe));
  }

  /// Schreibt neue Angaben an genau diese Exemplare.
  void _angabenAendern(Map<CollectionEntry, Angaben> neu) {
    setState(() {
      for (var i = 0; i < _collection.length; i++) {
        final a = neu[_collection[i]];
        if (a != null) _collection[i] = _collection[i].mit(angaben: a);
      }
    });
    _persist();
  }

  /// Hinweis mit "Rückgängig" - der vorige weicht ihm.
  void _meldenMitZurueck(String text, VoidCallback zurueck) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 6),
      persist: false,
      action: SnackBarAction(label: 'Rückgängig', onPressed: zurueck),
    ));

  /// "Nami", "2× Nami" oder "3 Karten".
  static String _welche(Iterable<CollectionEntry> karten) {
    final erste = karten.first.card, anzahl = karten.length;
    if (karten.any((e) => e.card.id != erste.id)) return '$anzahl Karten';
    return anzahl == 1 ? erste.name : '${tausender(anzahl)}× ${erste.name}';
  }

  /// Legt Exemplare von einem Ordner in einen anderen. Alles andere an ihnen bleibt, auch
  /// Zeitpunkt und Platz in der Sammlung. Ohne [von] liegen sie danach nur noch in [ziel].
  void _verschieben(List<CollectionEntry> eintraege, ScanFolder ziel, String? von) {
    final herkunft =
        _ordnerSetzen(eintraege, (e) => ordnerUmgehaengt(e.ordner, von: von, nach: ziel.id));
    if (herkunft.isEmpty) return;
    _meldenMitZurueck('${_welche(herkunft.keys)} nach „${ziel.name}" verschoben', () => _zuruecklegen(herkunft));
  }

  /// Kopiert Exemplare in einen Ordner. [weitere]: Es sind neue Karten, die extra zaehlen. Sonst
  /// stehen dieselben zusaetzlich dort und zaehlen weiter einmal.
  void _kopieren(List<CollectionEntry> eintraege, ScanFolder ziel, {required bool weitere}) {
    if (!weitere) {
      final herkunft = _ordnerSetzen(eintraege, (e) => ordnerDazu(e.ordner, ziel.id));
      if (herkunft.isEmpty) return;
      _meldenMitZurueck(
        '${_welche(herkunft.keys)} ${herkunft.length == 1 ? 'steht' : 'stehen'} jetzt auch in „${ziel.name}"',
        () => _zuruecklegen(herkunft),
      );
      return;
    }
    if (eintraege.isEmpty) return;
    final jetzt = DateTime.now();
    final neu = [
      for (final e in eintraege)
        // Zum Tauschen steht weiter nur die alte
        CollectionEntry(
            card: e.card, folderId: ziel.id, how: 'manual', at: jetzt, angaben: e.angaben.mitTausch(false)),
    ];
    final zurueck = _aufnehmen(neu);
    _meldenMitZurueck('${_welche(neu)} zusätzlich in „${ziel.name}"', zurueck);
  }

  Map<CollectionEntry, List<String>> _ordnerSetzen(
      List<CollectionEntry> eintraege, List<String> Function(CollectionEntry e) neu) {
    late final Map<CollectionEntry, List<String>> herkunft;
    setState(() => herkunft = ordnerAendern(_collection, eintraege, neu));
    if (herkunft.isNotEmpty) _persist();
    return herkunft;
  }

  /// Nimmt [_ordnerSetzen] zurueck. Was seither geaendert wurde, bleibt, wo es jetzt liegt.
  void _zuruecklegen(Map<CollectionEntry, List<String>> herkunft) {
    var zurueck = 0;
    setState(() => zurueck = ordnerZurueck(_collection, herkunft, {for (final f in _folders) f.id}));
    _persist();
    if (zurueck < herkunft.length) {
      _melden('${kartenZahl(herkunft.length - zurueck)} ließ${herkunft.length - zurueck == 1 ? '' : 'en'} sich nicht zurücklegen.');
    }
  }

  Future<void> _tauschlisteOeffnen() => TauschlisteSeite.oeffnen(
        context,
        TauschlisteSeite(
          spiel: spiel,
          sammlung: () => _collection,
          stand: _stand,
          preisVon: _priceOf,
          ausgabeVon: (k) => switch (_versionWahl[k.id]) {
            null => null,
            final wahl => _versionen?.produkt(k.baseId, wahl)?.ausgabe,
          },
          preisStand: () => _priceAsOf,
          onGetauscht: (l) => _entfernen(l, text: l.length == 1 ? '${l.single.card.name} getauscht' : '${kartenZahl(l.length)} getauscht'),
          onNichtMehr: (l) => _angabenAendern({for (final e in l) e: e.angaben.mitTausch(false)}),
        ),
      );

  /// Suche oeffnen und Karten von Hand aufnehmen.
  Future<void> _karteSuchen() async {
    final matcher = _matcher;
    if (matcher == null) return;
    await KarteHinzufuegenSeite.oeffnen(
      context,
      spiel: spiel,
      spielKatalog: spiel.vieleAusgaben ? _katalog : null,
      besitzVon: (k) => _besitzJeMotiv[k.id] ?? 0,
      katalog: matcher.cards,
      ordner: _folders,
      aktiverOrdner: _activeFolderId,
      preisVon: _priceOf,
      onHinzufuegen: _karteHinzufuegen,
    );
  }

  /// Nimmt eine Karte von Hand auf - wie ein Scan, nur ohne Kamera: Sie landet vorn in der
  /// Sammlung, und eine gesuchte Karte wird von der Wunschliste gestrichen. "Rueckgaengig"
  /// nimmt beides zurueck.
  void _karteHinzufuegen(OpCard card, int anzahl, String folderId) {
    final jetzt = DateTime.now(), angaben = _vorgabe.fuerNeue(card);
    final neu = [
      for (var i = 0; i < anzahl; i++)
        CollectionEntry(card: card, folderId: folderId, how: 'manual', at: jetzt, angaben: angaben),
    ];
    final zurueck = _aufnehmen(neu);
    final ordnerName = _folders.firstWhere((f) => f.id == folderId, orElse: () => _activeFolder).name;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${tausender(anzahl)}× ${[card.name, '(${_ausgabeText(card)})', if (angaben.kurz.isNotEmpty) '· ${angaben.kurz}'].join(' ')} in „$ordnerName"'),
      duration: const Duration(seconds: 5),
      persist: false, // sonst bleibt ein Hinweis mit Knopf stehen, bis man ihn wegwischt
      action: SnackBarAction(label: 'Rückgängig', onPressed: zurueck),
    ));
  }

  /// Nimmt neue Exemplare vorn auf und streicht sie von der Wunschliste. Was zurueckkommt, macht
  /// beides rueckgaengig.
  VoidCallback _aufnehmen(List<CollectionEntry> neu) {
    final wunschVorher = Map.of(_wunschliste.eintraege);
    setState(() => _collection.insertAll(0, neu));
    for (final e in neu) {
      _wunschliste.abhaken(e.card);
    }
    _persist();
    return () {
      final menge = Set<CollectionEntry>.identity()..addAll(neu);
      setState(() => _collection.removeWhere(menge.contains));
      for (final id in {for (final e in neu) ...[e.card.id, e.card.baseId]}) {
        _wunschliste.setzen(id, wunschVorher[id] ?? 0);
      }
      _persist();
    };
  }

  /// "Parallele" bei One Piece, "NEO-266 Foil" bei Magic.
  String _ausgabeText(OpCard card) =>
      spiel.vieleAusgaben ? '${card.baseId}${card.alt ? ' ${card.motivName}' : ''}' : card.motivName;

  /// Mehrere Karten auf einmal vormerken, mit Rueckmeldung.
  void _aufWunschliste(Map<String, int> karten) {
    final neu = _wunschliste.hinzufuegen(karten);
    _melden(neu == 0
        ? 'Diese Karten stehen schon auf der Wunschliste.'
        : '$neu Karte(n) auf die Wunschliste gesetzt.');
  }

  // ------------------------------------------------------------------- Entfernen und Zurueckholen

  /// Entfernt genau diese Exemplare, merkt sie im Verlauf und bietet "Rückgängig" an.
  ///
  /// [ausOrdner]: Was auch in einem anderen Ordner steht, verlaesst nur diesen und bleibt in der
  /// Sammlung. Ohne ihn gehen alle ganz.
  void _entfernen(List<CollectionEntry> eintraege, {String? ausOrdner, bool melden = true, String? text}) {
    final menge = Set<CollectionEntry>.identity()..addAll(eintraege);
    final betroffen = _collection.where(menge.contains).toList();
    if (betroffen.isEmpty) return;
    final nurHeraus = betroffen.where((e) => bleibtAnderswo(e, ausOrdner)).toList();
    menge.removeAll(nurHeraus);
    final weg = betroffen.where(menge.contains).toList();
    late final List<GeloeschteKarte> gemerkt;
    late final Map<CollectionEntry, List<String>> herkunft;
    setState(() {
      _collection.removeWhere(menge.contains);
      gemerkt = _imVerlaufMerken(weg);
      herkunft = ordnerAendern(_collection, nurHeraus, (e) => ordnerOhne(e.ordner, {ausOrdner!}));
    });
    _persist();
    if (!melden) return;
    final heraus = herkunft.isEmpty
        ? null
        : 'aus „${_folders.where((f) => f.id == ausOrdner).firstOrNull?.name ?? 'dem Ordner'}" genommen';
    final meldung = weg.isEmpty
        ? '${_welche(herkunft.keys)} $heraus'
        : '${weg.any((e) => e.card.id != weg.first.card.id) ? kartenZahl(weg.length) : '${tausender(weg.length)}× ${weg.first.card.name}'} entfernt'
            '${heraus == null ? '' : ', ${herkunft.length} nur $heraus'}';
    _meldenMitZurueck(text ?? meldung, () {
      if (herkunft.isNotEmpty) _zuruecklegen(herkunft);
      _zurueckholen(gemerkt);
    });
  }

  List<GeloeschteKarte> _imVerlaufMerken(List<CollectionEntry> weg) => _geloescht.aufnehmen(
        weg.map((e) => e.toStored()),
        (id) => _folders.where((f) => f.id == id).firstOrNull?.name ?? '',
      );

  /// Holt geloeschte Karten zurueck, jede an ihren alten Platz und in ihren alten Ordner.
  void _zurueckholen(List<GeloeschteKarte> karten) {
    final matcher = _matcher;
    if (matcher == null || karten.isEmpty) return;
    final plan = wiederherstellungsPlan(
      karten,
      _folders,
      ausweichOrdner: _folders.any((f) => f.id == _activeFolderId) ? _activeFolderId : _folders.first.id,
    );
    final bekannt = <CollectionEntry>[];
    final unbekannt = <StoredScan>[];
    for (final s in plan.scans) {
      final card = matcher.byId(s.cardId);
      card == null ? unbekannt.add(s) : bekannt.add(CollectionEntry.ausScan(card, s));
    }
    setState(() {
      _folders = plan.ordner;
      nachZeitEinsetzen(_collection, bekannt, (e) => e.at);
      // Im Katalog fehlende IDs gehen nicht verloren - wie beim Laden
      _unresolvedScans = [..._unresolvedScans, ...unbekannt];
      _geloescht.entnehmen(karten);
    });
    _persist();
    _melden('${kartenZahl(karten.length)} zurückgeholt.');
  }

  Future<void> _geloeschteOeffnen() => GeloeschtSeite.oeffnen(
        context,
        GeloeschtSeite(
          geloescht: _geloescht,
          karteVon: (id) => _matcher?.byId(id),
          onWiederherstellen: _zurueckholen,
          onLeeren: () {
            setState(_geloescht.leeren);
            _persist();
          },
        ),
      );

  /// Stellt die angegebenen Exemplare auf ein anderes Motiv um.
  ///
  /// [wahlZuruecksetzen]: Der Nutzer hat eine Version gewaehlt, die automatisch zu diesem
  /// Motiv gehoert - eine fruehere eigene Wahl fuer das Motiv gilt dann nicht mehr.
  void _switchArtwork(List<CollectionEntry> entries, OpCard replacement, {bool wahlZuruecksetzen = false}) {
    var umgestellt = 0;
    final menge = Set<CollectionEntry>.identity()..addAll(entries);
    setState(() {
      for (final (i, e) in _collection.indexed) {
        if (!menge.contains(e)) continue;
        _collection[i] = e.mit(card: replacement);
        umgestellt++;
      }
      if (wahlZuruecksetzen) _versionWahl.remove(replacement.id);
    });
    if (umgestellt == 0) return;
    _persist();
    if (wahlZuruecksetzen) _zielpreise.neuerBezug(replacement.id, _priceOf(replacement));
    final motiv = replacement.produkt == null
        ? replacement.motivName
        : '${_ausgabeText(replacement)} · ${replacement.produkt}';
    _melden(umgestellt == 1 ? '${spiel.vieleAusgaben ? 'Ausgabe' : 'Motiv'} gewechselt: $motiv' : '$umgestellt Exemplare umgestellt: $motiv');
  }

  // ------------------------------------------------------------------- Import

  Future<void> _import() async {
    final matcher = _matcher;
    if (matcher == null) return;

    final sicherungVom = await CollectionStore.backupTime(spiel: spiel);
    if (!mounted) return;

    final plan = await showImportSheet(
      context,
      matcher: matcher,
      folders: _folders,
      activeFolderId: _activeFolderId,
      priceOf: _priceOf,
      sicherungVom: sicherungVom,
      onKarteSuchen: _karteSuchen,
      // Damit eine Cardmarket-Datei ihre Produktnummern der richtigen Version zuordnet
      versionen: _versionen,
      katalog: _katalog,
      onRueckgaengig: () async {
        if (await CollectionStore.restoreBackup(spiel: spiel)) {
          await _sammlungNeuLaden();
          _melden('Der letzte Import wurde rückgängig gemacht.');
        }
      },
    );
    if (plan == null) return;
    await _importAnwenden(plan);
  }

  /// Schreibt einen bestaetigten Import in die Sammlung.
  ///
  /// Vorher wird immer der bisherige Stand gesichert - ein Fehlgriff ist damit
  /// umkehrbar, solange kein zweiter Import hinterherkommt.
  Future<void> _importAnwenden(ImportPlan plan) async {
    final r = plan.result;

    // Vollstaendige Wiederherstellung: der gespeicherte Zustand wird woertlich
    // zurueckgeschrieben, samt Ordnern, Preisauswahl und unbekannten Eintraegen.
    if (r.format == ImportFormat.sicherung &&
        plan.modus == ImportMode.ersetzen &&
        r.sicherungRoh != null) {
      final ok = await CollectionStore.importRaw(r.sicherungRoh!, spiel: spiel);
      if (!ok) {
        _melden('Die Sicherung ließ sich nicht einspielen — es wurde nichts verändert.');
        return;
      }
      await _sammlungNeuLaden();
      _melden('Sammlung wiederhergestellt: ${kartenZahl(r.kartenAnzahl)}.', rueckgaengig: true);
      return;
    }

    await CollectionStore.backupNow(spiel: spiel);

    final folders = [..._folders];
    var naechsteId = DateTime.now().millisecondsSinceEpoch;
    String neueOrdnerId() => '${naechsteId++}';

    // Zielordner bestimmen
    String? festesZiel;
    if (plan.ziel == ImportZiel.aktiverOrdner) {
      festesZiel = plan.ordnerId ?? _activeFolderId;
    } else if (plan.ziel == ImportZiel.neuerOrdner) {
      final name = (plan.neuerName ?? '').trim();
      final vorhanden = folders.where((f) => f.name.toLowerCase() == name.toLowerCase());
      if (vorhanden.isNotEmpty) {
        festesZiel = vorhanden.first.id;
      } else {
        festesZiel = neueOrdnerId();
        folders.add(ScanFolder(id: festesZiel, name: name.isEmpty ? 'Import' : name));
      }
    }

    /// Ordner einer Zeile - bei "aus der Datei" ueber ID, sonst ueber den Namen.
    String ordnerFuer(ImportRow z) {
      if (festesZiel != null) return festesZiel;
      final id = z.ordnerId;
      if (id != null && folders.any((f) => f.id == id)) return id;
      final name = z.ordnerName?.trim();
      if (name != null && name.isNotEmpty) {
        final treffer = folders.where((f) => f.name.toLowerCase() == name.toLowerCase());
        if (treffer.isNotEmpty) return treffer.first.id;
        final neu = id ?? neueOrdnerId();
        folders.add(ScanFolder(id: neu, name: name));
        return neu;
      }
      return _activeFolderId;
    }

    // Was soll am Ende wo liegen
    final zuSchreiben = <({OpCard card, String folder, int anzahl, Angaben angaben})>[];
    final zielOrdner = <String>{};
    for (final z in r.treffer) {
      final ordner = ordnerFuer(z);
      zielOrdner.add(ordner);
      zuSchreiben.add((card: z.card!, folder: ordner, anzahl: z.anzahl, angaben: z.angaben));
    }

    final ersetzt = plan.modus == ImportMode.ersetzen
        ? ordnerErsetzen(_collection, zielOrdner, zuSchreiben)
        : (bestand: [..._collection], mengen: [for (final s in zuSchreiben) s.anzahl]);
    final neu = ersetzt.bestand;

    String stelle(OpCard card, String folder) => '${card.id}\u0000$folder';
    final mengen = plan.modus == ImportMode.auffuellen
        ? CollectionImport.nochFehlend(
            [for (final s in zuSchreiben) (stelle: stelle(s.card, s.folder), angaben: s.angaben, anzahl: s.anzahl)],
            [for (final e in neu) for (final o in e.ordner) (stelle: stelle(e.card, o), angaben: e.angaben)],
          )
        : ersetzt.mengen;

    final jetzt = DateTime.now();
    for (final (zeile, s) in zuSchreiben.indexed) {
      for (var i = 0; i < mengen[zeile]; i++) {
        neu.add(CollectionEntry(card: s.card, folderId: s.folder, how: 'import', at: jetzt, angaben: s.angaben));
      }
    }
    final geschrieben = mengen.fold<int>(0, (s, n) => s + n);

    // Neueste zuerst, wie es die Sammlung auch sonst haelt
    neu.sort((a, b) => b.at.compareTo(a.at));

    // Versionswahl aus der Datei: Cardmarket-Produktnummer oder Spalte "Preiswahl". Nur, was
    // es fuer diese Nummer wirklich gibt und nicht ohnehin automatisch gilt - eine Wahl aus
    // alten Dateien (bis v0.12 ein Listenplatz) faellt so von selbst heraus.
    final wahlen = <String, int>{};
    final versionen = _versionen;
    if (versionen != null) {
      for (final z in r.treffer) {
        final w = z.preiswahl, card = z.card;
        if (w == null || card == null) continue;
        final v = versionen.produkt(card.baseId, w);
        if (v != null && !v.istStandardFuer(card)) wahlen[card.id] = w;
      }
    }

    setState(() {
      _folders = folders;
      _collection
        ..clear()
        ..addAll(neu);
      _versionWahl.addAll(wahlen);
      if (festesZiel != null && folders.any((f) => f.id == festesZiel)) {
        _activeFolderId = festesZiel;
      }
    });
    await _persist();

    final nichtZugeordnet = r.fehler.length;
    _melden(
      '${kartenZahl(geschrieben)} übernommen'
      '${wahlen.isNotEmpty ? ', ${wahlen.length} mit eigener Cardmarket-Version' : ''}'
      '${nichtZugeordnet > 0 ? ', $nichtZugeordnet Zeilen nicht zugeordnet' : ''}.',
      rueckgaengig: true,
    );
  }

  void _melden(String text, {bool rueckgaengig = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      duration: Duration(seconds: rueckgaengig ? 8 : 4),
      persist: false,
      action: rueckgaengig
          ? SnackBarAction(
              label: 'Rückgängig',
              onPressed: () async {
                if (await CollectionStore.restoreBackup(spiel: spiel)) {
                  await _sammlungNeuLaden();
                  _melden('Der Import wurde rückgängig gemacht.');
                }
              },
            )
          : null,
    ));
  }

  /// Wie oft jede Spielkarte in der Sammlung liegt, Motiv und Ausgabe egal. Bei One Piece ist
  /// der Schluessel die Kartennummer.
  ///
  /// Einmal je Aufbau gezaehlt statt je Abfrage: Der Deck-Reiter fragt fuer rund 5.000
  /// Turnierdecks mit je 15 bis 20 Karten - bei 1.000 gesammelten Karten waren das ueber
  /// 80 Millionen Vergleiche bei jedem Aufbau, also auch nach jedem einzelnen Scan.
  Map<String, int> _besitzZaehlen() {
    final zaehler = <String, int>{};
    for (final e in _collection) {
      final gruppe = e.card.gruppe;
      zaehler[gruppe] = (zaehler[gruppe] ?? 0) + 1;
    }
    return zaehler;
  }

  OpCard? _cardOf(String baseId) {
    final matcher = _matcher;
    if (matcher == null) return null;
    return matcher.byId(baseId) ?? matcher.byId('$baseId-ALT');
  }

  Future<void> _manageFolders() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ordner', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                const SizedBox(height: 4),
                const Text('Neu gescannte Karten landen im ausgewählten Ordner.',
                    style: TextStyle(color: kDim, fontSize: 12.5)),
                const SizedBox(height: 14),
                for (final folder in _folders)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      folder.id == _activeFolderId ? Icons.folder : Icons.folder_outlined,
                      color: folder.id == _activeFolderId ? kGold : kDim,
                    ),
                    title: Text(folder.name, style: const TextStyle(fontSize: 14.5)),
                    subtitle: Text(kartenZahl(_collection.where((e) => e.liegtIn(folder.id)).length),
                        style: const TextStyle(color: kDim, fontSize: 12)),
                    trailing: _folders.length > 1
                        ? IconButton(
                            icon: const Icon(Icons.delete_outline, size: 19, color: kDim),
                            onPressed: () async {
                              final ok = await _confirmDeleteFolder(folder);
                              if (ok) setSheetState(() {});
                            },
                          )
                        : null,
                    onTap: () {
                      setState(() => _activeFolderId = folder.id);
                      _persist();
                      Navigator.pop(ctx2);
                    },
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () async {
                    final created = await _createFolder();
                    if (created != null) setSheetState(() {});
                  },
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  label: const Text('Neuen Ordner anlegen'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Fragt nach einem Namen und legt den Ordner an. [aktivieren]: Neue Scans landen ab jetzt dort.
  Future<ScanFolder?> _createFolder({bool aktivieren = true}) async {
    // Ohne eigenen Controller: Der waere schon freigegeben, waehrend der Dialog noch zugeht
    var eingabe = '';
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Neuer Ordner'),
        content: TextField(
          onChanged: (v) => eingabe = v,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'z. B. Tauschkarten'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, eingabe.trim()),
            child: const Text('Anlegen'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return null;
    final folder = ScanFolder(id: DateTime.now().millisecondsSinceEpoch.toString(), name: name);
    setState(() {
      _folders = [..._folders, folder];
      if (aktivieren) _activeFolderId = folder.id;
    });
    await _persist();
    return folder;
  }

  Future<bool> _confirmDeleteFolder(ScanFolder folder) async {
    final darin = _collection.where((e) => e.liegtIn(folder.id)).toList();
    final bleiben = darin.where((e) => bleibtAnderswo(e, folder.id)).length, gehen = darin.length - bleiben;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text('„${folder.name}" löschen?'),
        content: Text(darin.isEmpty
            ? 'Der Ordner ist leer.'
            : [
                if (gehen > 0)
                  '${gehen == 1 ? 'Eine Karte darin wird' : '$gehen Karten darin werden'} ebenfalls entfernt. '
                      'Du findest sie danach unter „Gelöschte Karten" und kannst sie zurückholen.',
                if (bleiben > 0)
                  '${bleiben == 1 ? 'Eine Karte steht' : '$bleiben Karten stehen'} auch in einem anderen Ordner und '
                      '${bleiben == 1 ? 'bleibt' : 'bleiben'} dort.',
              ].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ok != true) return false;
    setState(() {
      // Vor dem Loeschen des Ordners merken - danach ist sein Name weg
      final gehen = _collection.where((e) => e.liegtIn(folder.id) && !bleibtAnderswo(e, folder.id)).toList();
      _imVerlaufMerken(gehen);
      final menge = Set<CollectionEntry>.identity()..addAll(gehen);
      _collection.removeWhere(menge.contains);
      ordnerAendern(_collection, List.of(_collection), (e) => ordnerOhne(e.ordner, {folder.id}));
      // Karten, die der Katalog gerade nicht kennt, folgen derselben Regel
      _unresolvedScans = [
        for (final s in _unresolvedScans)
          if (ordnerOhne(s.ordner, {folder.id}) case final rest when rest.isNotEmpty) s.inOrdnern(rest) else s,
      ];
      _folders = _folders.where((f) => f.id != folder.id).toList();
      if (_activeFolderId == folder.id) _activeFolderId = _folders.first.id;
    });
    await _persist();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final bereit = spiel.istOnePiece || (_katalog != null && _matcher != null);
    return Scaffold(
      body: Column(
        children: [
          _spielLeiste(),
          Expanded(
            // Den Platz der Statusleiste nimmt schon die Zeile oben ein
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: bereit
                  ? Builder(builder: _inhalt)
                  : SpielEinrichtung(
                      spiel: spiel,
                      stand: _ladeStand,
                      fehler: _ladeFehler,
                      onErneut: () => unawaited(_ladeSpiel(vonVorn: true)),
                    ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: bereit ? _reiterLeiste() : null,
    );
  }

  /// Schmale Zeile ueber allem: welches Spiel offen ist, und der Weg zurueck zur Auswahl.
  Widget _spielLeiste() => Material(
        color: kSurface,
        child: SafeArea(
          bottom: false,
          child: InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: SizedBox(
              height: 38,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_left, size: 22, color: kDim),
                  const SizedBox(width: 2),
                  Icon(spiel.zeichen, size: 18, color: spiel.farbe),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(spiel.kurz,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  const Text('Spiel wechseln', style: TextStyle(fontSize: 12, color: kDim)),
                  const SizedBox(width: 14),
                ],
              ),
            ),
          ),
        ),
      );

  /// Decks der anderen Spiele: Ranglisten, Precons, eigene Decks.
  Widget _spielDecks(SpielKatalog katalog, Map<String, int> besitz) => SpielDecksView(
        umgebung: SpielDeckUmgebung(
          katalog: katalog,
          decks: _meineDecks,
          besitz: (k) => besitz[k.gruppe] ?? 0,
          besitzStand: _datenStand,
          preisVon: _priceOf,
          aufWunschliste: _aufWunschliste,
          meta: _spielMeta,
          precons: _precons,
          laedt: _decksLoading,
          onAktualisieren: () => unawaited(_abgleichen()),
        ),
      );

  Widget _inhalt(BuildContext context) {
    final besitz = _besitzZaehlen();
    int besitzVon(String baseId) => besitz[baseId.toUpperCase()] ?? 0;
    final katalog = _katalog;
    final update = widget.update;
    return Stack(
        children: [
          IndexedStack(
            index: _tab,
            children: [
              ScannerView(
                spiel: spiel,
                foilAn: _alsFoil,
                onFoil: spiel.foilName == null ? null : (an) => setState(() => _alsFoil = an),
                matcher: _matcher,
                // Die Kamera laeuft nur, solange der Reiter sichtbar ist. Vorher lief sie im
                // IndexedStack immer weiter - und nahm Karten auf, waehrend man die Sammlung
                // ansah und das Handy ueber dem Tisch hielt.
                aktiv: _tab == 0,
                activeFolderName: _activeFolder.name,
                onScanned: _onScanned,
                onPickFolder: _manageFolders,
                onKarteSuchen: _karteSuchen,
                vorgabe: _vorgabe,
                onVorgabe: () => unawaited(_vorgabeWaehlen()),
                leiste: _zuletztLeiste(),
              ),
              CollectionView(
                spiel: spiel,
                entries: _collection,
                folders: _folders,
                laedt: _matcher == null,
                loadFailed: _loadFailed,
                onScannen: () => setState(() => _tab = 0),
                onEntfernen: (karten, ausOrdner) => _entfernen(karten, ausOrdner: ausOrdner),
                onVerschieben: _verschieben,
                onKopieren: _kopieren,
                onNeuerOrdner: () => _createFolder(aktivieren: false),
                onEinsDazu: _einsDazu,
                onAngaben: _angabenAendern,
                onTauschliste: () => unawaited(_tauschlisteOeffnen()),
                onGeloeschte: () => unawaited(_geloeschteOeffnen()),
                geloeschteAnzahl: _geloescht.anzahl,
                onSwitchArtwork: _switchArtwork,
                variantsOf: (card) => _matcher?.variantsOf(card) ?? [card],
                onManageFolders: _manageFolders,
                onImport: _import,
                onKarteSuchen: _karteSuchen,
                onCheckUpdate: () => unawaited(_updateSuchen()),
                onSicherung: widget.sicherung == null ? null : () => unawaited(_sicherungOeffnen()),
                appVersion: update?.version ?? '',
                priceOf: _priceOf,
                versionenVon: _versionenVon,
                wahlVon: (card) => _versionWahl[card.id],
                onWaehleVersion: _waehleVersion,
                priceAsOf: _priceAsOf,
                historyStore: _historyStore,
                wunschliste: _wunschliste,
                zielpreise: _zielpreise,
                onPreisaenderungen: _matcher == null ? null : () => unawaited(preisaenderungenOeffnen()),
                neueMeldungen: _neueMeldungen,
              ),
              KartenView(umgebung: _kartenUmgebung(), aktiv: _tab == 2),
              OverviewView(
                spiel: spiel,
                fuss: QuellenZeile(spiel: spiel),
                entries: _collection,
                katalog: _matcher?.cards ?? const [],
                priceOf: _priceOf,
                setInfos: _setInfos,
                historyStore: _historyStore,
                aktiv: _tab == 3,
                wunschliste: _wunschliste,
                zielpreise: _zielpreise,
                karteVon: (id) => _matcher?.byId(id),
                aufWunschliste: _aufWunschliste,
              ),
              if (katalog != null)
                _spielDecks(katalog, besitz)
              else
                DecksView(
                  data: _decks,
                  meta: _meta,
                  loading: _decksLoading,
                  ownedCount: besitzVon,
                  cardOf: _cardOf,
                  aufWunschliste: _aufWunschliste,
                  umgebung: DeckUmgebung(
                    decks: _meineDecks,
                    matcher: _matcher,
                    besitzZurNummer: besitzVon,
                    aufWunschliste: _aufWunschliste,
                  ),
                  onRefresh: _loadDecks,
                ),
            ],
          ),
          // Schwebt ueber der Navigationsleiste, nicht im Layoutfluss: Die Ansichten
          // berechnen ihre Kopfzeilen selbst, ein eingeschobener Streifen wuerde sie
          // verschieben und die Kamera stauchen.
          if (update != null)
            ListenableBuilder(
              listenable: update,
              builder: (context, _) => switch (update.hinweis) {
                null => const SizedBox.shrink(),
                final info => Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: UpdateBanner(
                      info: info,
                      onAnsehen: () => unawaited(_updateAnsehen()),
                      onSchliessen: update.hinweisAusblenden,
                    ),
                  ),
              },
            ),
        ],
    );
  }

  Widget _reiterLeiste() => NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: kSurface,
        indicatorColor: kAccent,
        height: 62,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner, color: Colors.white),
            label: 'Scannen',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _collection.isNotEmpty,
              label: Text(tausender(_collection.length)),
              backgroundColor: kGold,
              textColor: const Color(0xFF241A00),
              child: const Icon(Icons.grid_view_outlined),
            ),
            selectedIcon: const Icon(Icons.grid_view, color: Colors.white),
            label: 'Sammlung',
          ),
          const NavigationDestination(
            icon: Icon(Icons.manage_search),
            selectedIcon: Icon(Icons.manage_search, color: Colors.white),
            label: 'Karten',
          ),
          const NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights, color: Colors.white),
            label: 'Übersicht',
          ),
          const NavigationDestination(
            icon: Icon(Icons.style_outlined),
            selectedIcon: Icon(Icons.style, color: Colors.white),
            label: 'Decks',
          ),
        ],
        // Reihenfolge der Ziele = Reihenfolge im IndexedStack oben
      );
}
