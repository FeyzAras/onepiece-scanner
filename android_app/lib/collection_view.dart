import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'angaben.dart';
import 'angaben_blatt.dart';
import 'anzahl_blatt.dart';
import 'anzahl_regler.dart';
import 'ausgaben_wahl.dart';
import 'card_model.dart';
import 'card_versions.dart';
import 'cardmarket_link.dart';
import 'collection_export.dart';
import 'collection_store.dart';
import 'druck_karte.dart';
import 'export_blatt.dart';
import 'line_chart.dart';
import 'ordner_logik.dart';
import 'price_history.dart';
import 'spiel.dart';
import 'widgets.dart';
import 'wishlist.dart';
import 'wishlist_view.dart';
import 'zielpreis.dart';
import 'zielpreis_view.dart';

/// Ein Eintrag der Sammlung: eine Karte, wie oft sie gescannt wurde und in welchem Ordner.
class CollectionEntry {
  final OpCard card;
  final String folderId;

  /// Weitere Ordner, in denen dieselbe Karte steht ([StoredScan.auchIn]). Gezaehlt wird sie einmal.
  final List<String> auchIn;
  final String how;
  final DateTime at;

  /// Sprache, Zustand, zum Tauschen.
  final Angaben angaben;

  CollectionEntry({
    required this.card,
    required this.folderId,
    this.auchIn = const [],
    required this.how,
    required this.at,
    this.angaben = Angaben.leer,
  });

  CollectionEntry.ausScan(this.card, StoredScan s)
      : folderId = s.folderId,
        auchIn = s.auchIn,
        how = s.how,
        at = s.at,
        angaben = s.angaben;

  /// Alle Ordner der Karte, ihr eigentlicher zuerst.
  List<String> get ordner => [folderId, ...auchIn];

  bool liegtIn(String ordnerId) => folderId == ordnerId || auchIn.contains(ordnerId);

  /// Dasselbe Exemplar mit anderem Motiv, in anderen Ordnern (nie leer) oder mit anderen Angaben.
  CollectionEntry mit({OpCard? card, List<String>? ordner, Angaben? angaben}) => CollectionEntry(
        card: card ?? this.card,
        folderId: ordner?.first ?? folderId,
        auchIn: ordner?.sublist(1) ?? auchIn,
        how: how,
        at: at,
        angaben: angaben ?? this.angaben,
      );

  late final StoredScan _gespeichert =
      StoredScan(cardId: card.id, folderId: folderId, auchIn: auchIn, how: how, at: at, angaben: angaben);

  /// Immer derselbe - er behaelt seinen Text zum Speichern ([StoredScan.json]).
  StoredScan toStored() => _gespeichert;
}

/// Zusammengefasste Karte: gleiche Karte mehrfach gescannt -> eine Zeile mit Anzahl.
class StackedCard {
  final OpCard card;
  final List<CollectionEntry> entries;

  /// Tatsaechlich geltender Einzelpreis - entweder der automatisch zugeordnete
  /// oder der vom Nutzer gewaehlte.
  final double unitPrice;

  StackedCard(this.card, this.entries, this.unitPrice);

  int get count => entries.length;
  double get totalValue => unitPrice * count;
  String get how => entries.first.how;

  /// Wann die neueste davon aufgenommen wurde.
  late final DateTime neueste = entries.map((e) => e.at).reduce((x, y) => x.isAfter(y) ? x : y);
}

enum SortMode { neueste, name, set, preis }

extension SortModeLabel on SortMode {
  String get label => switch (this) {
        SortMode.neueste => 'Zuletzt gescannt',
        SortMode.name => 'Name',
        SortMode.set => 'Set',
        SortMode.preis => 'Preis',
      };
}

class CollectionView extends StatefulWidget {
  final Spiel spiel;
  final List<CollectionEntry> entries;
  final List<ScanFolder> folders;

  /// Entfernt genau diese Exemplare; sie stehen danach im Verlauf der geloeschten Karten. Was
  /// auch in einem anderen Ordner steht, verlaesst nur [ausOrdner]. Null = ueberall heraus.
  final void Function(List<CollectionEntry> entries, String? ausOrdner) onEntfernen;

  /// Zieht genau diese Exemplare von [von] nach [ziel] um. Ohne [von] liegen sie danach nur dort.
  final void Function(List<CollectionEntry> entries, ScanFolder ziel, String? von) onVerschieben;

  /// Kopiert genau diese Exemplare nach [ziel]: als weitere Karten, oder dieselben zusaetzlich dort.
  final void Function(List<CollectionEntry> entries, ScanFolder ziel, {required bool weitere}) onKopieren;

  /// Fragt nach einem Namen und legt einen Ordner an, in den verschoben oder kopiert wird.
  /// Null = abgebrochen.
  final Future<ScanFolder?> Function() onNeuerOrdner;

  /// Nimmt ein weiteres Exemplar derselben Karte in den Ordner auf.
  final void Function(OpCard card, String folderId) onEinsDazu;

  /// Schreibt neue Angaben (Sprache, Zustand, zum Tauschen) an genau diese Exemplare.
  final void Function(Map<CollectionEntry, Angaben> neu) onAngaben;

  /// Oeffnet die Tauschliste. Null = kein Eintrag dafuer.
  final VoidCallback? onTauschliste;

  /// Oeffnet die Seite "Gelöschte Karten". Null = kein Eintrag dafuer.
  final VoidCallback? onGeloeschte;

  /// Wie viele Karten im Verlauf der geloeschten stehen.
  final int geloeschteAnzahl;

  /// Stellt Exemplare auf ein anderes Motiv um. [wahlZuruecksetzen]: die gewaehlte Version
  /// ist die automatische des Ziels, eine fruehere eigene Wahl dort entfaellt.
  final void Function(List<CollectionEntry> entries, OpCard replacement, {bool wahlZuruecksetzen}) onSwitchArtwork;

  /// Alle Motive derselben Kartennummer (Normalversion, Parallelen, Nachdrucke).
  final List<OpCard> Function(OpCard card) variantsOf;
  final VoidCallback onManageFolders;

  /// Oeffnet das Import-Blatt. Liegt in main.dart, weil nur dort der Bestand liegt.
  final VoidCallback onImport;

  /// Oeffnet die Suche, um eine Karte von Hand aufzunehmen. Null = kein Knopf.
  final VoidCallback? onKarteSuchen;

  /// Wechselt zum Scanner - angeboten, solange die Sammlung leer ist. Null = kein Knopf.
  final VoidCallback? onScannen;

  /// Sucht gezielt nach einer neuen App-Version.
  final VoidCallback? onCheckUpdate;

  /// Oeffnet die automatische Sicherung. Null = kein Eintrag im Menue.
  final VoidCallback? onSicherung;

  /// Installierte Version, z.B. "0.9.0" - fuer die Anzeige im Menue.
  final String appVersion;

  /// Geltender Einzelpreis einer Karte (automatisch zugeordnet oder vom Nutzer gewaehlt).
  final double Function(OpCard card) priceOf;

  /// Alle Cardmarket-Versionen dieser Kartennummer, guenstigste zuerst.
  final List<KartenVersion> Function(OpCard card) versionenVon;

  /// Welche Version der Nutzer fuer diese Karte gewaehlt hat (Produktnummer), oder null.
  final int? Function(OpCard card) wahlVon;

  /// Merkt sich eine Version, oder setzt bei null auf die automatische zurueck.
  final void Function(OpCard card, KartenVersion? version) onWaehleVersion;

  /// Stand der geltenden Preisdaten.
  final String priceAsOf;

  /// true, solange die Sammlung noch gelesen wird. Sonst stuende dort fuer einen Moment, sie
  /// sei leer - und das ist beim Oeffnen eines Spiels das Erste, was man sieht.
  final bool laedt;

  /// true, wenn die gespeicherte Sammlung beim Start nicht gelesen werden konnte.
  final bool loadFailed;

  /// Preisverlaeufe fuer die Kurve in den Kartendetails. Ohne ihn keine Kurve.
  final HistoryStore? historyStore;

  /// Fuer den Stern in den Kartendetails - etwa, um weitere Exemplare zu suchen.
  final Wunschliste? wunschliste;

  /// Fuer den Zielpreis in den Kartendetails.
  final Zielpreise? zielpreise;

  /// Oeffnet die Preisaenderungen der Sammlung. Null = kein Knopf.
  final VoidCallback? onPreisaenderungen;

  /// Meldungen des Preisalarms, die der Nutzer noch nicht gesehen hat.
  final int neueMeldungen;

  const CollectionView({
    super.key,
    this.spiel = Spiel.onePiece,
    required this.entries,
    required this.folders,
    this.laedt = false,
    this.loadFailed = false,
    this.historyStore,
    this.wunschliste,
    this.zielpreise,
    this.onPreisaenderungen,
    this.neueMeldungen = 0,
    required this.onEntfernen,
    required this.onVerschieben,
    required this.onKopieren,
    required this.onNeuerOrdner,
    required this.onEinsDazu,
    required this.onAngaben,
    this.onTauschliste,
    this.onGeloeschte,
    this.geloeschteAnzahl = 0,
    required this.onSwitchArtwork,
    required this.variantsOf,
    required this.onManageFolders,
    required this.onImport,
    this.onKarteSuchen,
    this.onScannen,
    this.onCheckUpdate,
    this.onSicherung,
    this.appVersion = '',
    required this.priceOf,
    required this.versionenVon,
    required this.wahlVon,
    required this.onWaehleVersion,
    required this.priceAsOf,
  });

  @override
  State<CollectionView> createState() => _CollectionViewState();
}

class _CollectionViewState extends State<CollectionView> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  SortMode _sort = SortMode.neueste;
  String? _folderFilter; // null = alle Ordner

  /// Mehrfachauswahl: die markierten Karten nach Karten-ID. Null = kein Auswahlmodus.
  ///
  /// Nach ID statt nach Platz in der Liste: So bleibt die Auswahl beim Suchen und Sortieren
  /// stehen, und man kann nacheinander nach mehreren Karten suchen und sie zusammen loeschen.
  Set<String>? _auswahl;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Exemplare einer Karte im gerade gezeigten Ordner, neueste zuerst - ohne die Suche.
  List<CollectionEntry> _exemplare(String cardId) => widget.entries
      .where((e) => e.card.id == cardId && _imGezeigten(e))
      .toList();

  /// Steht die Karte im gerade gezeigten Ordner?
  bool _imGezeigten(CollectionEntry e) => switch (_folderFilter) { null => true, final id => e.liegtIn(id) };

  StackedCard _stapel(List<CollectionEntry> exemplare) =>
      StackedCard(exemplare.first.card, exemplare, widget.priceOf(exemplare.first.card));

  void _auswahlUmschalten(String cardId) {
    if (_auswahl == null) _auswahlStarten();
    setState(() {
      final auswahl = {..._auswahl!};
      if (!auswahl.remove(cardId)) auswahl.add(cardId);
      _auswahl = auswahl;
    });
  }

  void _auswahlStarten() {
    // Ein Hinweis ("2 Karten entfernt") laege sonst genau ueber dem Knopf "Karten entfernen".
    // "Rückgängig" geht dabei nicht verloren: Dasselbe kann der Verlauf der geloeschten Karten.
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    setState(() => _auswahl = {});
  }

  void _auswahlBeenden() => setState(() => _auswahl = null);

  List<StackedCard> get _stacked {
    final q = _query.toLowerCase();
    bool passt(OpCard k) =>
        q.isEmpty ||
        k.name.toLowerCase().contains(q) ||
        (k.nameDe?.toLowerCase().contains(q) ?? false) ||
        k.id.toLowerCase().contains(q) ||
        // Bei One Piece der Name des Displays, bei den anderen Spielen der des Sets
        (!k.spiel.istOnePiece && (k.produkt?.toLowerCase().contains(q) ?? false)) ||
        k.setCode.toLowerCase().contains(q) ||
        // "op18" findet auch Karten aus dem OP-18-Display mit fremder Nummer
        k.produktSets.any((s) => s.toLowerCase().contains(q)) ||
        k.cardType.toLowerCase().contains(q);

    final byCard = <String, List<CollectionEntry>>{};
    for (final e in widget.entries) {
      if (_imGezeigten(e)) byCard.putIfAbsent(e.card.id, () => []).add(e);
    }
    // Gesucht wird je Karte, nicht je Exemplar
    final stacks = [for (final l in byCard.values) if (passt(l.first.card)) _stapel(l)];

    switch (_sort) {
      case SortMode.neueste:
        stacks.sort((a, b) => b.neueste.compareTo(a.neueste));
        break;
      case SortMode.name:
        stacks.sort((a, b) => a.card.name.toLowerCase().compareTo(b.card.name.toLowerCase()));
        break;
      case SortMode.set:
        stacks.sort((a, b) {
          if (a.card.ordnung >= 0 && b.card.ordnung >= 0) {
            final o = a.card.ordnung.compareTo(b.card.ordnung);
            return o != 0 ? o : a.card.motivIndex.compareTo(b.card.motivIndex);
          }
          final bySet = a.card.setCode.compareTo(b.card.setCode);
          return bySet != 0 ? bySet : a.card.baseId.compareTo(b.card.baseId);
        });
        break;
      case SortMode.preis:
        stacks.sort((a, b) => b.unitPrice.compareTo(a.unitPrice));
        break;
    }
    return stacks;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.laedt) return const Center(child: CircularProgressIndicator());
    final stacks = _stacked;
    final totalCards = stacks.fold<int>(0, (s, x) => s + x.count);
    final totalValue = stacks.fold<double>(0, (s, x) => s + x.totalValue);

    return PopScope(
      // "Zurück" beendet erst die Auswahl, dann die App
      canPop: _auswahl == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _auswahlBeenden();
      },
      child: Column(children: _teile(stacks, totalCards, totalValue)),
    );
  }

  List<Widget> _teile(List<StackedCard> stacks, int totalCards, double totalValue) => [
        _header(totalCards, totalValue, stacks),
        Expanded(
          child: stacks.isEmpty
              ? _emptyState()
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 0.56,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: stacks.length,
                  itemBuilder: (context, i) => _cardTile(stacks[i]),
                ),
        ),
        if (_auswahl != null) _auswahlFuss(),
      ];

  // ------------------------------------------------------------------ Mehrfachauswahl

  /// Die markierten Stapel. Karten, die es im gezeigten Ordner nicht mehr gibt, fallen weg.
  List<StackedCard> get _markierte {
    // Ein Durchgang durch die Sammlung, nicht einer je Karte: "Alle" bei 20.000 Karten hielt die App an
    final jeKarte = <String, List<CollectionEntry>>{for (final id in _auswahl ?? const <String>{}) id: []};
    if (jeKarte.isEmpty) return const [];
    for (final e in widget.entries) {
      if (_imGezeigten(e)) jeKarte[e.card.id]?.add(e);
    }
    return [for (final l in jeKarte.values) if (l.isNotEmpty) _stapel(l)];
  }

  Widget _auswahlKopf(List<StackedCard> sichtbar) {
    final anzahl = _markierte.length;
    final alleMarkiert = sichtbar.isNotEmpty && sichtbar.every((s) => _auswahl!.contains(s.card.id));
    return Row(
      children: [
        IconButton(
          onPressed: _auswahlBeenden,
          tooltip: 'Auswahl beenden',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, size: 21),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(anzahl == 0 ? 'Karten antippen' : '${tausender(anzahl)} ausgewählt',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        TextButton(
          onPressed: sichtbar.isEmpty
              ? null
              : () => setState(() {
                    final ids = sichtbar.map((s) => s.card.id);
                    _auswahl = alleMarkiert ? ({..._auswahl!}..removeAll(ids)) : {..._auswahl!, ...ids};
                  }),
          child: Text(alleMarkiert ? 'Keine' : 'Alle'),
        ),
      ],
    );
  }

  Widget _auswahlFuss() {
    final markierte = _markierte;
    final karten = markierte.fold<int>(0, (s, x) => s + x.count);
    final alleTausch = markierte.isNotEmpty && markierte.every((s) => s.entries.every((e) => e.angaben.tausch));
    Widget neben(IconData icon, String text, void Function(List<StackedCard>) tun) => Expanded(
          child: OutlinedButton.icon(
            onPressed: markierte.isEmpty ? null : () => tun(markierte),
            icon: Icon(icon, size: 18),
            // Nicht in Rot wie sonst: Direkt darunter steht das rote Entfernen
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              iconColor: markierte.isEmpty ? null : kGold,
              side: const BorderSide(color: kChip),
              minimumSize: const Size.fromHeight(44),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        );
    return Container(
      color: kSurface,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              neben(Icons.swap_horiz, alleTausch ? 'Nicht tauschen' : 'Zum Tauschen', _auswahlTauschen),
              const SizedBox(width: 8),
              neben(Icons.translate, 'Sprache, Zustand', _auswahlAngaben),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              neben(Icons.drive_file_move_outlined, 'Verschieben', _auswahlVerschieben),
              const SizedBox(width: 8),
              neben(Icons.copy_all_outlined, 'Kopieren', _auswahlKopieren),
            ],
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: markierte.isEmpty ? null : () => _auswahlEntfernen(markierte),
            icon: const Icon(Icons.delete_outline, size: 18),
            style: FilledButton.styleFrom(
              backgroundColor: kAccent,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            // Wie viele gehen, muss ganz zu lesen sein - lieber kleiner als abgeschnitten
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(markierte.isEmpty ? 'Entfernen' : '${_karten(karten)} entfernen'),
            ),
          ),
        ],
      ),
    );
  }

  static String _karten(int n) => kartenZahl(n);

  /// Die Karten fuer das [AnzahlBlatt]. [zusatz] beschreibt, was gleiche Karten unterscheidet.
  List<AnzahlPosten> _posten(List<StackedCard> stapel, [String Function(StackedCard s)? zusatz]) {
    final zeilen = <String, int>{};
    for (final s in stapel) {
      zeilen.update(s.card.id, (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final s in stapel)
        AnzahlPosten(
          karte: s.card,
          name: s.card.name,
          unten: '${s.card.baseId} · ${s.card.motivName}${s.count > 1 ? ' · du hast ${s.count}' : ''}',
          zusatz: zusatz?.call(s) ?? '',
          anzahl: s.count,
          // Steht dieselbe Karte in mehreren Zeilen, muss sich auch eine einzelne abwaehlen lassen
          waehlbar: s.count > 1 || zeilen[s.card.id]! > 1,
        ),
    ];
  }

  static List<CollectionEntry> _davon(List<StackedCard> stapel, List<int> wieviele) =>
      [for (final (i, s) in stapel.indexed) ...s.entries.take(wieviele[i])];

  /// Fragt nach, wie viele Exemplare je Karte gehen sollen, und entfernt sie dann zusammen.
  Future<void> _auswahlEntfernen(List<StackedCard> markierte) async {
    final ordner = _folderFilter;
    final alle = [for (final s in markierte) ...s.entries];
    final mehrfach = alle.any((e) => e.auchIn.isNotEmpty);
    final nurHeraus = alle.every((e) => bleibtAnderswo(e, ordner));
    // Steht eine Karte in mehreren Ordnern, muss zu sehen sein, welches Exemplar geht
    final stapel = mehrfach ? _nachExemplaren(alle) : markierte;
    final wahl = await AnzahlBlatt.zeigen(
      context,
      AnzahlBlatt<void>(
        posten: _posten(stapel, mehrfach ? _exemplarText : null),
        titel: nurHeraus ? 'Aus „${_ordnerName(ordner!)}" nehmen' : 'Aus der Sammlung entfernen',
        hinweis: [
          if (!nurHeraus) 'Du findest sie danach unter „Gelöschte Karten" und kannst sie zurückholen.',
          if (mehrfach && ordner != null)
            'Karten, die auch in einem anderen Ordner stehen, verlassen nur „${_ordnerName(ordner)}".',
          if (mehrfach && ordner == null) 'Karten in mehreren Ordnern verschwinden aus allen.',
        ].join(' '),
        antworten: [
          AnzahlAntwort(
            wert: null,
            text: (n) => nurHeraus ? '${_karten(n)} herausnehmen' : '${_karten(n)} entfernen',
            farbe: kAccent,
          ),
        ],
      ),
    );
    if (wahl == null || !mounted) return;
    _auswahlBeenden();
    widget.onEntfernen(_davon(stapel, wahl.anzahl), ordner);
  }

  Future<void> _auswahlVerschieben(List<StackedCard> markierte) =>
      _verschieben([for (final s in markierte) ...s.entries], von: _folderFilter, schliessen: _auswahlBeenden);

  Future<void> _auswahlKopieren(List<StackedCard> markierte) =>
      _kopieren([for (final s in markierte) ...s.entries], schliessen: _auswahlBeenden);

  /// Fragt nach dem Zielordner und, wenn eine Karte mehrfach dabei ist, nach der Anzahl. Dann
  /// ruft es [schliessen] auf und verschiebt - der Hinweis mit "Rückgängig" laege sonst unter
  /// dem offenen Blatt.
  ///
  /// [von]: der Ordner, aus dem sie kommen. Null = aus allen, in denen sie stehen.
  Future<void> _verschieben(List<CollectionEntry> eintraege,
      {required String? von, required VoidCallback schliessen}) async {
    // Was schon im Zielordner liegt, zaehlt nicht mit
    bool zieht(CollectionEntry e, String ziel) =>
        !gleicheOrdner(ordnerUmgehaengt(e.ordner, von: von, nach: ziel), e.ordner);
    final wahl = await _zielFragen(
      eintraege,
      titel: 'Wohin verschieben?',
      hinweis: von == null && eintraege.any((e) => e.auchIn.isNotEmpty)
          ? 'Karten, die in mehreren Ordnern stehen, liegen danach nur noch im neuen.'
          : null,
      geht: zieht,
    );
    if (wahl == null || !mounted) return;
    final zielId = wahl.ordner?.id;
    final zuBewegen = zielId == null ? eintraege : eintraege.where((e) => zieht(e, zielId)).toList();
    final stapel = _nachExemplaren(zuBewegen);
    final mehrereOrdner = von == null && zuBewegen.map((e) => e.ordner.join('\n')).toSet().length > 1;
    var gewaehlt = zuBewegen;
    if (zuBewegen.map((e) => e.card.id).toSet().length < zuBewegen.length) {
      final antwort = await AnzahlBlatt.zeigen(
        context,
        AnzahlBlatt<void>(
          posten: _posten(stapel, (s) => _exemplarText(s, woher: mehrereOrdner)),
          titel: wahl.ordner == null ? 'In einen neuen Ordner' : 'Nach „${wahl.ordner!.name}"',
          hinweis: 'Sprache, Zustand und Preis bleiben an der Karte.',
          antworten: [AnzahlAntwort(wert: null, text: (n) => '${_karten(n)} verschieben')],
        ),
      );
      if (antwort == null || !mounted) return;
      gewaehlt = _davon(stapel, antwort.anzahl);
    }
    // Der neue Ordner entsteht erst jetzt: Wer vorher abbricht, behaelt keinen leeren zurueck
    final ziel = wahl.ordner ?? await widget.onNeuerOrdner();
    if (ziel == null || !mounted) return;
    schliessen();
    widget.onVerschieben(gewaehlt, ziel, von);
  }

  /// Fragt nach dem Zielordner und danach immer, wie gezaehlt wird: ob es dieselbe Karte ist
  /// oder eine weitere, weiss nur der Nutzer. Die Anzahl steht im selben Blatt.
  Future<void> _kopieren(List<CollectionEntry> eintraege, {required VoidCallback schliessen}) async {
    final wahl = await _zielFragen(eintraege, titel: 'Wohin kopieren?', geht: (e, ziel) => !e.liegtIn(ziel));
    if (wahl == null || !mounted) return;
    final zielId = wahl.ordner?.id;
    final stapel = _nachExemplaren(
        zielId == null ? eintraege : eintraege.where((e) => !e.liegtIn(zielId)).toList());
    final mehrereOrdner = stapel.map((s) => s.entries.first.ordner.join('\n')).toSet().length > 1;
    final antwort = await AnzahlBlatt.zeigen(
      context,
      AnzahlBlatt<bool>(
        posten: _posten(stapel, (s) => _exemplarText(s, woher: _folderFilter == null && mehrereOrdner)),
        titel: wahl.ordner == null ? 'In einen neuen Ordner kopieren' : 'Nach „${wahl.ordner!.name}" kopieren',
        hinweis: 'Wie soll die App zählen?',
        antworten: [
          AnzahlAntwort(
            wert: false,
            icon: Icons.link,
            text: (_) => 'Nur einmal zählen',
            erklaerung: (n) => n == 1
                ? 'Dieselbe Karte steht in beiden Ordnern und bekommt ein Zeichen. Anzahl und Wert bleiben gleich.'
                : 'Dieselben Karten stehen in beiden Ordnern und bekommen ein Zeichen. Anzahl und Wert bleiben gleich.',
          ),
          AnzahlAntwort(
            wert: true,
            icon: Icons.library_add_outlined,
            text: (n) => n == 1 ? 'Als weitere Karte zählen' : 'Als ${tausender(n)} weitere Karten zählen',
            erklaerung: (n) => 'Du hast sie wirklich noch einmal. Anzahl und Wert steigen.',
          ),
        ],
      ),
    );
    if (antwort == null || !mounted) return;
    final ziel = wahl.ordner ?? await widget.onNeuerOrdner();
    if (ziel == null || !mounted) return;
    schliessen();
    widget.onKopieren(_davon(stapel, antwort.anzahl), ziel, weitere: antwort.antwort);
  }

  /// Gleiche Karten getrennt nach Ordnern, Sprache und Zustand - damit klar ist, welche geht.
  List<StackedCard> _nachExemplaren(List<CollectionEntry> eintraege) {
    final gruppen = <(String, String, Angaben), List<CollectionEntry>>{};
    for (final e in eintraege) {
      gruppen.putIfAbsent((e.card.id, e.ordner.join('\n'), e.angaben), () => []).add(e);
    }
    return [for (final g in gruppen.values) _stapel(g)];
  }

  /// Was die Exemplare einer Zeile aus [_nachExemplaren] gemeinsam haben.
  String _exemplarText(StackedCard s, {bool woher = false}) {
    final e = s.entries.first;
    return [
      if (e.angaben.kurz.isNotEmpty) e.angaben.kurz,
      if (e.angaben.tausch) 'zum Tauschen',
      if (e.auchIn.isNotEmpty) 'in ${_ordnerNamen(e.ordner)}' else if (woher) 'aus „${_ordnerName(e.folderId)}"',
    ].join(' · ');
  }

  String _ordnerName(String id) => widget.folders.where((f) => f.id == id).firstOrNull?.name ?? 'ohne Ordner';

  /// „A", „B" und „C"
  String _ordnerNamen(Iterable<String> ids) {
    final namen = [for (final id in ids) '„${_ordnerName(id)}"'];
    return namen.length < 2 ? namen.join() : '${namen.sublist(0, namen.length - 1).join(', ')} und ${namen.last}';
  }

  /// Fragt nach dem Zielordner. Ein Ergebnis ohne Ordner heisst: in einen neuen. [geht] sagt,
  /// ob sich fuer eine Karte dort etwas aendert; wo das fuer keine gilt, ist kein Ziel.
  Future<({ScanFolder? ordner})?> _zielFragen(
    List<CollectionEntry> eintraege, {
    required String titel,
    String? hinweis,
    required bool Function(CollectionEntry e, String ziel) geht,
  }) {
    return showModalBottomSheet<({ScanFolder? ordner})>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              if (hinweis != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Text(hinweis, style: const TextStyle(fontSize: 12, color: kDim)),
                ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final f in widget.folders)
                      if (!eintraege.any((e) => geht(e, f.id)))
                        ListTile(
                          enabled: false,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                          leading: const Icon(Icons.folder_open),
                          title: Text(f.name, style: const TextStyle(fontSize: 14.5)),
                          subtitle: Text(eintraege.length == 1 ? 'Hier liegt sie schon' : 'Hier liegen sie schon',
                              style: const TextStyle(fontSize: 12)),
                        )
                      else
                        ListTile(
                          key: ValueKey('ziel-${f.id}'),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                          leading: const Icon(Icons.folder_outlined, color: kGold),
                          title: Text(f.name, style: const TextStyle(fontSize: 14.5)),
                          subtitle: Text(_karten(widget.entries.where((e) => e.liegtIn(f.id)).length),
                              style: const TextStyle(fontSize: 12, color: kDim)),
                          onTap: () => Navigator.pop(ctx, (ordner: f)),
                        ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.pop(ctx, (ordner: null)),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  style: FilledButton.styleFrom(
                    backgroundColor: kChip,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                  ),
                  label: const Text('In einen neuen Ordner'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Setzt die markierten Karten auf die Tauschliste - oder nimmt sie herunter, wenn alle schon
  /// darauf stehen. Bei mehreren Exemplaren wird gefragt, wie viele davon zu haben sind.
  Future<void> _auswahlTauschen(List<StackedCard> markierte) async {
    if (markierte.every((s) => s.entries.every((e) => e.angaben.tausch))) {
      _auswahlBeenden();
      _tauschSetzen([for (final s in markierte) ...s.entries], false);
      return;
    }
    final wahl = markierte.every((s) => s.count == 1)
        ? (anzahl: [for (final _ in markierte) 1], antwort: null)
        : await AnzahlBlatt.zeigen(
            context,
            AnzahlBlatt<void>(
              posten: _posten(markierte),
              titel: 'Zum Tauschen anbieten',
              hinweis: 'Die Karten bleiben in deiner Sammlung, bis du sie als getauscht austrägst.',
              antworten: [AnzahlAntwort(wert: null, text: (n) => '${_karten(n)} anbieten')],
            ),
          );
    if (wahl == null || !mounted) return;
    final wieviele = wahl.anzahl;
    _auswahlBeenden();
    final neu = <CollectionEntry, Angaben>{};
    for (var i = 0; i < markierte.length; i++) {
      // Schon angebotene zuerst: "2" heisst danach genau zwei, nicht zwei weitere
      final e = markierte[i].entries;
      final reihe = [...e.where((x) => x.angaben.tausch), ...e.where((x) => !x.angaben.tausch)];
      for (var k = 0; k < reihe.length; k++) {
        neu[reihe[k]] = reihe[k].angaben.mitTausch(k < wieviele[i]);
      }
    }
    widget.onAngaben(neu);
    _tauschMelden(wieviele.fold(0, (s, n) => s + n), true);
  }

  void _tauschSetzen(List<CollectionEntry> eintraege, bool an) {
    widget.onAngaben({for (final e in eintraege) e: e.angaben.mitTausch(an)});
    _tauschMelden(eintraege.length, an);
  }

  void _tauschMelden(int karten, bool an) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(an ? '${_karten(karten)} auf der Tauschliste.' : '${_karten(karten)} von der Tauschliste genommen.'),
      persist: false,
      action: an && widget.onTauschliste != null
          ? SnackBarAction(label: 'Ansehen', onPressed: widget.onTauschliste!)
          : null,
    ));

  /// Sprache und Zustand fuer alle markierten Karten auf einmal.
  Future<void> _auswahlAngaben(List<StackedCard> markierte) async {
    final alle = [for (final s in markierte) ...s.entries];
    final e = await AngabenBlatt.zeigen(
      context,
      spiel: widget.spiel,
      titel: markierte.length == 1 ? markierte.single.card.name : _karten(alle.length),
      bisher: [for (final x in alle) x.angaben],
    );
    if (e == null || !mounted) return;
    _auswahlBeenden();
    widget.onAngaben({for (final x in alle) x: e.aenderung.auf(x.angaben)});
  }

  /// Die geltende Cardmarket-Version einer Karte: die gewaehlte, sonst die automatische.
  KartenVersion? _versionVon(OpCard card) {
    final versionen = widget.versionenVon(card);
    final wahl = widget.wahlVon(card);
    if (wahl != null) {
      final gewaehlt = versionen.where((v) => v.idProduct == wahl).firstOrNull;
      if (gewaehlt != null) return gewaehlt;
    }
    return versionen.where((v) => v.istStandardFuer(card)).firstOrNull;
  }

  /// Exportiert die ganze Sammlung oder einen Ordner - nie die Suchauswahl.
  ///
  /// Frueher wurde die gefilterte Liste exportiert: Wer einen Suchbegriff stehen hatte,
  /// sicherte ohne jeden Hinweis nur einen Teil. Jetzt fragt das Blatt ausdruecklich nach
  /// dem Umfang; vorgewaehlt ist der Ordner, der gerade angezeigt wird.
  Future<void> _exportieren() => zeigeExportBlatt(
        context,
        spiel: widget.spiel,
        eintraege: widget.entries,
        ordner: widget.folders,
        ordnerVorwahl: _folderFilter,
        preisVon: widget.priceOf,
        wahlVon: widget.wahlVon,
        versionVon: _versionVon,
        priceAsOf: widget.priceAsOf,
      );

  Widget _aktion(IconData icon, String text, VoidCallback onTap, {required String tooltip, int neu = 0}) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Tooltip(
          message: tooltip,
          child: ActionChip(
            avatar: Icon(icon, size: 15, color: kGold),
            label: Text(text, style: const TextStyle(fontSize: 12)),
            backgroundColor: kRow,
            side: neu > 0 ? const BorderSide(color: kGold) : BorderSide.none,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            labelPadding: const EdgeInsets.only(left: 3, right: 4),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onPressed: onTap,
          ),
        ),
      );

  Widget _header(int totalCards, double totalValue, List<StackedCard> stacks) {
    final distinct = stacks.length;
    final zumTauschen = widget.entries.where((e) => e.angaben.tausch).length;
    return Container(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 10, left: 14, right: 14, bottom: 8),
      color: kSurface,
      child: Column(
        children: [
          if (widget.loadFailed)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x33FF5252),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x66FF5252)),
              ),
              child: const Text(
                'Die gespeicherte Sammlung konnte nicht gelesen werden. '
                'Eine Kopie der Daten wurde gesichert und ist nicht verloren — '
                'bitte melde dich, bevor du neu scannst.',
                style: TextStyle(fontSize: 12, height: 1.35),
              ),
            ),
          if (_auswahl != null)
            _auswahlKopf(stacks)
          else
            Row(
              children: [
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: tausender(totalCards), style: const TextStyle(color: kGold, fontWeight: FontWeight.bold, fontSize: 18)),
                    TextSpan(text: ' ${totalCards == 1 ? 'Karte' : 'Karten'} · ${tausender(distinct)} verschiedene', style: const TextStyle(fontSize: 13, color: kDim)),
                  ])),
                ),
                Text(formatEuro(totalValue),
                    style: const TextStyle(color: kGold, fontWeight: FontWeight.bold, fontSize: 15)),
                if (widget.onKarteSuchen != null)
                  IconButton(
                    onPressed: widget.onKarteSuchen,
                    tooltip: 'Karte suchen und hinzufügen',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_circle_outline, size: 20, color: kDim),
                  ),
                // Bewusst IMMER sichtbar: Nach einer Neuinstallation ist die Sammlung
                // leer - und genau dann braucht man das Wiederherstellen.
                IconButton(
                  onPressed: widget.onImport,
                  tooltip: 'Liste einlesen oder Sicherung wiederherstellen',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.file_download_outlined, size: 20, color: kDim),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Mehr',
                  icon: const Icon(Icons.more_vert, size: 20, color: kDim),
                  color: kRow,
                  padding: EdgeInsets.zero,
                  onSelected: (wahl) {
                    if (wahl == 'update') widget.onCheckUpdate?.call();
                    if (wahl == 'geloescht') widget.onGeloeschte?.call();
                    if (wahl == 'tausch') widget.onTauschliste?.call();
                    if (wahl == 'sicherung') widget.onSicherung?.call();
                  },
                  itemBuilder: (_) => [
                    if (widget.onTauschliste != null)
                      const PopupMenuItem(
                        value: 'tausch',
                        child: Row(
                          children: [
                            Icon(Icons.swap_horiz, size: 18),
                            SizedBox(width: 10),
                            Text('Tauschliste'),
                          ],
                        ),
                      ),
                    // Auch hier im Menue: Die Knopfzeile darunter fehlt bei leerer Sammlung,
                    // und wer alles geloescht hat, braucht den Verlauf am dringendsten.
                    if (widget.onGeloeschte != null)
                      const PopupMenuItem(
                        value: 'geloescht',
                        child: Row(
                          children: [
                            Icon(Icons.restore_from_trash_outlined, size: 18),
                            SizedBox(width: 10),
                            Text('Gelöschte Karten'),
                          ],
                        ),
                      ),
                    if (widget.onSicherung != null)
                      const PopupMenuItem(
                        value: 'sicherung',
                        child: Row(
                          children: [
                            Icon(Icons.shield_outlined, size: 18),
                            SizedBox(width: 10),
                            Flexible(child: Text('Automatische Sicherung')),
                          ],
                        ),
                      ),
                    if (widget.onCheckUpdate != null)
                      const PopupMenuItem(
                        value: 'update',
                        child: Row(
                          children: [
                            Icon(Icons.system_update, size: 18),
                            SizedBox(width: 10),
                            Text('Nach Update suchen'),
                          ],
                        ),
                      ),
                    PopupMenuItem(
                      enabled: false,
                      child: Text(
                        widget.appVersion.isEmpty ? appName : '$appName ${widget.appVersion}',
                        style: const TextStyle(fontSize: 12, color: kDim),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          // Haengt an der GESAMTEN Sammlung, nicht an der gefilterten Ansicht - sonst waeren
          // die Knoepfe genau dann weg, wenn ein Filter nichts findet. Zielpreise gibt es auch
          // ohne eigene Karten; der Weg zu ihnen darf dann nicht fehlen.
          if ((widget.entries.isNotEmpty || !(widget.zielpreise?.leer ?? true)) && _auswahl == null)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                runSpacing: 6,
                children: [
                  if (widget.onPreisaenderungen != null)
                    _aktion(
                      Icons.trending_up,
                      widget.neueMeldungen > 0 ? 'Preisänderungen · ${widget.neueMeldungen} neu' : 'Preisänderungen',
                      widget.onPreisaenderungen!,
                      tooltip: 'Welche Karten teurer oder günstiger wurden, und der Preisalarm',
                      neu: widget.neueMeldungen,
                    ),
                  if (widget.entries.isNotEmpty) ...[
                    _aktion(Icons.ios_share, 'Exportieren', _exportieren,
                        tooltip: 'Als Datei speichern oder teilen – für Cardmarket, Excel oder als Sicherung'),
                    _aktion(Icons.checklist, 'Auswählen', _auswahlStarten,
                        tooltip: 'Mehrere Karten markieren: verschieben, kopieren, tauschen, Sprache und Zustand setzen, entfernen'),
                    if (widget.onTauschliste != null && zumTauschen > 0)
                      _aktion(Icons.swap_horiz, 'Tauschliste · $zumTauschen', widget.onTauschliste!,
                          tooltip: 'Karten zum Tauschen ansehen und verschicken'),
                    if (widget.onGeloeschte != null && widget.geloeschteAnzahl > 0)
                      _aktion(Icons.restore_from_trash_outlined, 'Gelöscht · ${widget.geloeschteAnzahl}', widget.onGeloeschte!,
                          tooltip: 'Gelöschte Karten ansehen und zurückholen'),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v.trim()),
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Suchen: Name, Nummer, Set …',
              hintStyle: const TextStyle(color: kDim, fontSize: 14),
              prefixIcon: const Icon(Icons.search, size: 19, color: kDim),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18, color: kDim),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: kRow,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _folderChip(null, 'Alle Ordner'),
                for (final f in widget.folders) _folderChip(f.id, f.name),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: const Icon(Icons.create_new_folder_outlined, size: 15, color: kDim),
                    label: const Text('Ordner', style: TextStyle(fontSize: 12)),
                    backgroundColor: kRow,
                    side: BorderSide.none,
                    onPressed: widget.onManageFolders,
                  ),
                ),
                const SizedBox(width: 10),
                for (final mode in SortMode.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(mode.label, style: const TextStyle(fontSize: 12)),
                      selected: _sort == mode,
                      showCheckmark: false,
                      avatar: _sort == mode ? const Icon(Icons.sort, size: 14, color: Color(0xFF241A00)) : null,
                      selectedColor: kGold,
                      backgroundColor: kRow,
                      side: BorderSide.none,
                      labelStyle: TextStyle(color: _sort == mode ? const Color(0xFF241A00) : kDim),
                      onSelected: (_) => setState(() => _sort = mode),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _folderChip(String? id, String name) {
    final selected = _folderFilter == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Text(name, style: const TextStyle(fontSize: 12)),
        selected: selected,
        showCheckmark: false,
        selectedColor: kAccent,
        backgroundColor: kRow,
        side: BorderSide.none,
        labelStyle: TextStyle(color: selected ? Colors.white : kDim),
        // Eine Auswahl gilt nur fuer den Ordner, in dem sie getroffen wurde: Sonst gingen beim
        // Wechsel auf "Alle Ordner" auch die Exemplare aus den anderen Ordnern mit
        onSelected: (_) => setState(() {
          if (_folderFilter != id && _auswahl != null) _auswahl = {};
          _folderFilter = id;
        }),
      ),
    );
  }

  Widget _emptyState() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _query.isNotEmpty
                    ? 'Nichts gefunden für „$_query".'
                    : widget.entries.isEmpty
                        ? 'Noch keine Karten in deiner Sammlung.\nHalte eine Karte vor die Kamera, dann landet sie hier.'
                        : 'Noch keine Karten in diesem Ordner.\nScanne neue, oder hol vorhandene aus einem anderen '
                            'Ordner her: „Auswählen", dann „Verschieben" oder „Kopieren".',
                textAlign: TextAlign.center,
                style: const TextStyle(color: kDim, fontSize: 13.5, height: 1.5),
              ),
              // Nur wenn die Sammlung wirklich leer ist - nicht, wenn bloss der
              // Filter nichts findet. Das ist die Lage nach einer Neuinstallation.
              if (_query.isEmpty && widget.entries.isEmpty) ...[
                if (widget.onScannen != null) ...[
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: widget.onScannen,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Karten scannen'),
                  ),
                ],
                if (widget.onGeloeschte != null && widget.geloeschteAnzahl > 0) ...[
                  const SizedBox(height: 20),
                  FilledButton.tonalIcon(
                    onPressed: widget.onGeloeschte,
                    icon: const Icon(Icons.restore_from_trash_outlined, size: 18),
                    label: Text('Gelöschte Karten ansehen (${widget.geloeschteAnzahl})'),
                  ),
                ],
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: widget.onImport,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('Sicherung oder Liste einlesen'),
                ),
              ],
              if (widget.onKarteSuchen != null) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: widget.onKarteSuchen,
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Karte per Name suchen und hinzufügen'),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _cardTile(StackedCard stack) {
    final auswahl = _auswahl;
    final markiert = auswahl?.contains(stack.card.id) ?? false;
    return GestureDetector(
      onTap: () => auswahl == null ? _showDetails(stack) : _auswahlUmschalten(stack.card.id),
      onLongPress: () {
        HapticFeedback.selectionClick();
        _auswahlUmschalten(stack.card.id);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, c) => CardImage(card: stack.card, width: c.maxWidth, radius: BorderRadius.circular(9)),
                  ),
                ),
                if (auswahl != null) ...[
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: markiert ? Colors.black26 : Colors.black54,
                        borderRadius: BorderRadius.circular(9),
                        border: markiert ? Border.all(color: kGold, width: 3) : null,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Icon(
                      markiert ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 24,
                      color: markiert ? kGold : Colors.white70,
                      semanticLabel: markiert ? 'ausgewählt' : 'nicht ausgewählt',
                    ),
                  ),
                ],
                if (stack.entries.any((e) => e.angaben.tausch))
                  Positioned(right: 5, bottom: 5, child: _zeichen(Icons.swap_horiz, 'zum Tauschen')),
                if (stack.entries.any((e) => e.auchIn.isNotEmpty))
                  Positioned(left: 5, bottom: 5, child: _zeichen(Icons.link, 'steht in mehreren Ordnern')),
                if (stack.count > 1)
                  Positioned(
                    right: 5,
                    top: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: kAccent,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                      ),
                      child: Text('×${stack.count}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(stack.card.name,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
          Text(
            stack.card.foil || (stack.card.alt && widget.spiel.vieleAusgaben)
                ? '${stack.card.baseId} · ${stack.card.motivName}'
                : stack.card.id,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: kDim),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                stack.unitPrice > 0 ? formatEuro(stack.totalValue) : '–',
                style: const TextStyle(fontSize: 11, color: kGold, fontWeight: FontWeight.bold),
              ),
              // Hinweiszeichen, wenn die Zuordnung zur Druckvariante unsicher ist - es sei
              // denn, der Nutzer hat die Version selbst gewaehlt
              if (stack.card.price?.confidence == PriceConfidence.unsicher && widget.wahlVon(stack.card) == null)
                const Padding(
                  padding: EdgeInsets.only(left: 3),
                  child: Icon(Icons.help_outline, size: 11, color: kDim),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _zeichen(IconData icon, String bedeutung) => Container(
        padding: const EdgeInsets.all(3),
        decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
        child: Icon(icon, size: 15, color: kGold, semanticLabel: bedeutung),
      );

  // ------------------------------------------------------------ Motive und Versionen

  /// Alle Motive dieser Nummer als Bilder - Normalversion, Parallelen, Nachdrucke, jeweils
  /// mit dem Produkt, aus dem sie stammen. Antippen stellt das Exemplar um.
  Widget _motivAbschnitt(BuildContext ctx, StackedCard stack) {
    final karte = stack.card;
    if (karte is DruckKarte && widget.spiel.vieleAusgaben) return _ausgabeAbschnitt(ctx, stack, karte);
    final motive = [...widget.variantsOf(stack.card)]..sort((a, b) => a.motivIndex.compareTo(b.motivIndex));
    if (motive.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Motiv · ${motive.length} Versionen dieser Nummer',
              style: const TextStyle(fontSize: 12, color: kDim, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          const Text('Tippe auf das Bild, das deine Karte zeigt. Lange drücken vergrößert.',
              style: TextStyle(fontSize: 10.5, color: kDim)),
          const SizedBox(height: 8),
          SizedBox(
            height: 154,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: motive.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _motivKachel(ctx, stack, motive[i]),
            ),
          ),
        ],
      ),
    );
  }

  /// Bei Magic, Pokémon und Lorcana: normal oder Foil, und der Weg zu allen anderen Ausgaben.
  Widget _ausgabeAbschnitt(BuildContext ctx, StackedCard stack, DruckKarte karte) {
    final fassungen = widget.variantsOf(karte);
    final ausgaben = karte.karte.drucke.length;
    if (fassungen.length < 2 && ausgaben < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fassungen.length > 1)
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final f in fassungen)
                  ChoiceChip(
                    label: Text(
                      widget.priceOf(f) > 0 ? '${f.motivName} · ${formatEuro(widget.priceOf(f))}' : f.motivName,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    selected: f.id == karte.id,
                    showCheckmark: false,
                    selectedColor: kGold,
                    backgroundColor: kRow,
                    side: BorderSide.none,
                    labelStyle: TextStyle(color: f.id == karte.id ? const Color(0xFF241A00) : kDim),
                    onSelected: f.id == karte.id ? null : (_) => _motivWaehlen(ctx, stack, f),
                  ),
              ],
            ),
          if (ausgaben > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: () async {
                  final besitz = <String, int>{};
                  for (final e in widget.entries) {
                    besitz.update(e.card.id, (n) => n + 1, ifAbsent: () => 1);
                  }
                  final ziel = await AusgabenWahl.zeigen(
                    ctx,
                    karte: karte,
                    preisVon: widget.priceOf,
                    besitzVon: (k) => besitz[k.id] ?? 0,
                    foilVon: (d) => widget.variantsOf(d).where((k) => k.foil).firstOrNull,
                  );
                  if (ziel == null || ziel.id == karte.id || !ctx.mounted) return;
                  await _motivWaehlen(ctx, stack, ziel);
                },
                icon: const Icon(Icons.layers_outlined, size: 18),
                label: Text('Andere Ausgabe wählen ($ausgaben)'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _motivKachel(BuildContext ctx, StackedCard stack, OpCard motiv) {
    final aktuell = motiv.id == stack.card.id;
    return GestureDetector(
      onTap: aktuell ? null : () => _motivWaehlen(ctx, stack, motiv),
      onLongPress: () => FullScreenCard.show(ctx, motiv),
      child: SizedBox(
        width: 70,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                border: Border.all(color: aktuell ? kGold : Colors.transparent, width: 2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: CardImage(card: motiv, width: 62, radius: BorderRadius.circular(5)),
            ),
            const SizedBox(height: 4),
            Text(
              aktuell ? '✓ ${motiv.motivName}' : motiv.motivName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: aktuell ? kGold : Colors.white),
            ),
            Text(
              motiv.produkt ?? motiv.rarity,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9, color: kDim, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }

  /// Stellt Exemplare auf ein anderes Motiv um. Bei mehreren Exemplaren wird gefragt -
  /// wer drei Karten hat, hat vielleicht nur eine davon als Parallele.
  Future<void> _motivWaehlen(BuildContext ctx, StackedCard stack, OpCard ziel, {bool wahlZuruecksetzen = false}) async {
    var eintraege = [stack.entries.first];
    final wechsel = ziel is DruckKarte && widget.spiel.vieleAusgaben
        ? 'Sollen alle auf „${ziel.set.name}${ziel.alt ? ' (${ziel.motivName})' : ''}" wechseln oder nur eins?'
        : 'Sollen alle das Motiv „${ziel.motivName}" bekommen oder nur eins?';
    if (stack.count > 1) {
      final alle = await showDialog<bool>(
        context: ctx,
        builder: (d) => AlertDialog(
          backgroundColor: kSurface,
          title: const Text('Welche Exemplare?'),
          content: Text('Du hast ${stack.count} Exemplare von ${stack.card.name}. $wechsel'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Abbrechen')),
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Nur eins')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text('Alle ${stack.count}')),
          ],
        ),
      );
      if (alle == null) return;
      if (alle) eintraege = stack.entries;
    }
    if (!ctx.mounted) return;
    Navigator.pop(ctx);
    widget.onSwitchArtwork(eintraege, ziel, wahlZuruecksetzen: wahlZuruecksetzen);
  }

  /// Alle Cardmarket-Versionen dieser Nummer, nach Ausgabe gruppiert, zum Auswaehlen.
  ///
  /// Cardmarket fuehrt pro Nummer oft mehrere Versionen - bei OP17-040 den Booster-Druck,
  /// die Parallele, die Asien-Auflage und einen Nachdruck in OP-18, zwischen 0,06 und
  /// 74 EUR. Welche jemand hat, weiss nur er selbst. Deshalb steht hier alles mit Namen,
  /// und die automatische Zuordnung ist nur der Vorschlag.
  Widget _versionenAbschnitt(BuildContext ctx, StackedCard stack) {
    final card = stack.card;
    final versionen = widget.versionenVon(card);
    final standard = versionen.where((v) => v.istStandardFuer(card)).firstOrNull;
    if (versionen.isEmpty || (versionen.length == 1 && standard != null)) return const SizedBox.shrink();

    final wahlId = widget.wahlVon(card);
    final gewaehlt = wahlId == null ? null : versionen.where((v) => v.idProduct == wahlId).firstOrNull;
    final aktiv = gewaehlt ?? standard;
    final motive = {for (final m in widget.variantsOf(card)) m.motivIndex: m};
    // Asiatische Drucke haben bei One Piece eigene Produkte; die automatische Version ist die englische
    const asiatisch = {Sprache.ja, Sprache.ko, Sprache.zhs, Sprache.zht};
    final fremd = CollectionExport.nichtEnglisch(aktiv) || !versionen.any(CollectionExport.nichtEnglisch)
        ? null
        : stack.entries.map((e) => e.angaben.sprache).where(asiatisch.contains).firstOrNull;

    const rot = Color(0xFFFF8A8A);
    final (IconData icon, Color farbe, String status) = gewaehlt != null
        ? (Icons.check_circle_outline, kOk, 'von dir gewählt')
        : standard == null
            ? (Icons.help_outline, rot, 'keine Version zugeordnet – bitte wählen')
            : switch (card.price?.confidence) {
                PriceConfidence.eindeutig => (Icons.verified_outlined, kOk, 'automatisch, eindeutig zugeordnet'),
                PriceConfidence.paar => (Icons.help_outline, kGold, 'automatisch, Normal und Parallele unterschieden'),
                _ => (Icons.help_outline, rot, 'automatisch, Zuordnung unsicher'),
              };

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Welche Version hast du?', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              'Cardmarket führt ${versionen.length} Versionen dieser Nummer. '
              'Tippe auf deine – der Preis richtet sich danach.',
              style: const TextStyle(fontSize: 11, color: kDim, height: 1.35),
            ),
            if (fremd != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Du hast diese Karte auf ${fremd.label}. Cardmarket führt solche Karten als „Non-English" – '
                  'wähle unten diese Version, dann stimmen Preis und Export.',
                  style: const TextStyle(fontSize: 11.5, color: kGold, height: 1.35),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(icon, size: 14, color: farbe),
                const SizedBox(width: 5),
                Expanded(child: Text(status, style: TextStyle(fontSize: 11.5, color: farbe))),
                if (gewaehlt != null)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onWaehleVersion(card, null);
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('zurücksetzen', style: TextStyle(fontSize: 11.5, color: kDim)),
                  ),
              ],
            ),
            for (final gruppe in nachAusgabe(versionen, card)) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 2),
                child: Text(gruppe.ausgabe,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFD7DBE0))),
              ),
              for (final v in gruppe.versionen)
                _versionZeile(ctx, stack, v,
                    aktiv: identical(v, aktiv), standard: identical(v, standard), motive: motive),
            ],
            const SizedBox(height: 6),
            const Text(
              'Die Wahl gilt für alle Exemplare dieser Karte. Preise: Cardmarket-Trend. '
              '„Asia Region Legal" sind englische Karten für Asien, „Non-English" meist japanische. '
              'Das Pfeil-Symbol zeigt die Angebote einer Version aus Deutschland.',
              style: TextStyle(fontSize: 10.5, color: kDim, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _versionZeile(
    BuildContext ctx,
    StackedCard stack,
    KartenVersion v, {
    required bool aktiv,
    required bool standard,
    required Map<int, OpCard> motive,
  }) {
    final verknuepft = v.motive.map((i) => motive[i]).whereType<OpCard>().toList();
    final motiv = verknuepft.where((m) => m.id == stack.card.id).firstOrNull ?? verknuepft.firstOrNull;
    final hinweis = [if (motiv != null) motiv.motivName, if (standard) 'automatisch'].join(' · ');
    return InkWell(
      onTap: aktiv ? null : () => _versionWaehlen(ctx, stack, v, motive),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(aktiv ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 18, color: aktiv ? kGold : kDim),
            const SizedBox(width: 8),
            SizedBox(
              width: 24,
              child: motiv == null ? null : CardImage(card: motiv, width: 24, radius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(hinweis, style: TextStyle(fontSize: 11.5, color: aktiv ? Colors.white : kDim)),
            ),
            Text(
              formatEuro(v.preis),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: aktiv ? kGold : Colors.white),
            ),
            // Eigenes Symbol: Die Zeile selbst waehlt die Version
            AngeboteSymbol(
                key: ValueKey('angebote-${v.idProduct}'), version: v, nummer: stack.card.baseId, spiel: widget.spiel),
          ],
        ),
      ),
    );
  }

  /// Version waehlen. Gehoert sie automatisch zu einem anderen Motiv (die 25-EUR-Version
  /// ist die Parallele), wird das Exemplar auf dieses Motiv umgestellt - Bild und Preis
  /// passen dann zusammen.
  Future<void> _versionWaehlen(BuildContext ctx, StackedCard stack, KartenVersion v, Map<int, OpCard> motive) async {
    final card = stack.card;
    if (v.istStandardFuer(card)) {
      Navigator.pop(ctx);
      if (widget.wahlVon(card) != null) widget.onWaehleVersion(card, null);
      return;
    }
    final anderes = v.motive.map((i) => motive[i]).whereType<OpCard>().where((m) => m.id != card.id).firstOrNull;
    if (anderes != null) {
      await _motivWaehlen(ctx, stack, anderes, wahlZuruecksetzen: true);
      return;
    }
    Navigator.pop(ctx);
    widget.onWaehleVersion(card, v);
  }

  void _showDetails(StackedCard angetippt) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      // Das Blatt bleibt beim Aendern der Anzahl offen und zaehlt dafuer bei jedem Aufbau neu
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, neuAufbauen) => _detailBlatt(ctx, angetippt, () => neuAufbauen(() {})),
      ),
    );
  }

  /// "In der Sammlung − ×3 +" im Kartenblatt.
  Widget _anzahlZeile(BuildContext ctx, StackedCard stack, VoidCallback neuAufbauen) {
    final ordnerId = _folderFilter ?? stack.entries.first.folderId;
    final ordnerName = widget.folders.where((f) => f.id == ordnerId).firstOrNull?.name;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('In deiner Sammlung', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    // Nur bei mehreren Ordnern eine Frage, die sich stellt
                    if (widget.folders.length > 1 && ordnerName != null)
                      Text('Plus legt in „$ordnerName" ab',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: kDim)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnzahlRegler(
                anzahl: stack.count,
                letztesLoescht: true,
                minusHinweis: bleibtAnderswo(stack.entries.first, _folderFilter)
                    ? 'Aus diesem Ordner nehmen'
                    : stack.count == 1
                        ? 'Entfernen'
                        : 'Eine entfernen',
                plusHinweis: 'Noch eine gleiche Karte',
                onMinus: () => _imBlattEntfernen(ctx, stack, [stack.entries.first], neuAufbauen),
                onPlus: () {
                  widget.onEinsDazu(stack.card, ordnerId);
                  neuAufbauen();
                },
              ),
            ],
          ),
          const Divider(height: 10, color: kChip),
          ExemplarZeilen(
            exemplare: stack.entries,
            onBearbeiten: (gruppe) => _gruppeBearbeiten(ctx, stack, gruppe, neuAufbauen),
            onTausch: (gruppe, an) {
              widget.onAngaben({for (final e in gruppe) e: e.angaben.mitTausch(an)});
              neuAufbauen();
            },
          ),
          const Divider(height: 10, color: kChip),
          ..._ordnerZeilen(ctx, stack),
        ],
      ),
    );
  }

  /// In welchen Ordnern die Exemplare stehen, je mit "Verschieben" und "Kopieren". Ist ein
  /// Ordner gewaehlt, geht es nur um diesen; die anderen nennt die Zeile darunter.
  List<Widget> _ordnerZeilen(BuildContext ctx, StackedCard stack) {
    final gezeigt = _folderFilter;
    final jeOrdner = <String, List<CollectionEntry>>{};
    for (final e in stack.entries) {
      for (final id in gezeigt == null ? e.ordner : [gezeigt]) {
        jeOrdner.putIfAbsent(id, () => []).add(e);
      }
    }
    Widget knopf(String id, String tun, String text, VoidCallback onTap) => TextButton(
          key: ValueKey('$tun-$id'),
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: kGold,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          child: Text(text),
        );
    void zu() => Navigator.pop(ctx);
    return [
      for (final MapEntry(key: id, value: exemplare) in jeOrdner.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              const Icon(Icons.folder_outlined, size: 17, color: kDim),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${jeOrdner.length > 1 ? '${tausender(exemplare.length)}× ' : ''}${_ordnerName(id)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 15),
            child: Wrap(
              children: [
                knopf(id, 'verschieben', 'Verschieben', () => _verschieben(exemplare, von: id, schliessen: zu)),
                knopf(id, 'kopieren', 'Kopieren', () => _kopieren(exemplare, schliessen: zu)),
                // Unter "Alle Ordner" der einzige Weg, sie nur aus einem Ordner zu nehmen
                if (gezeigt == null && exemplare.every((e) => e.auchIn.isNotEmpty))
                  knopf(id, 'heraus', 'Herausnehmen', () {
                    zu();
                    widget.onEntfernen(exemplare, id);
                  }),
              ],
            ),
          ),
        ),
      ],
      if (stack.entries.any((e) => e.auchIn.isNotEmpty)) _mehrfachHinweis(stack),
    ];
  }

  /// Dass eine Karte in mehreren Ordnern steht, und was das Entfernen mit ihr macht.
  Widget _mehrfachHinweis(StackedCard stack) {
    final gezeigt = _folderFilter;
    final mehrfach = stack.entries.where((e) => e.auchIn.isNotEmpty).toList();
    final wo = _ordnerNamen({for (final e in mehrfach) ...e.ordner}..remove(gezeigt));
    final welche = mehrfach.length == stack.count
        ? (stack.count == 1 ? 'Dieselbe Karte steht' : 'Dieselben Karten stehen')
        : (mehrfach.length == 1 ? 'Eine davon steht' : '${mehrfach.length} davon stehen');
    final eine = mehrfach.length == 1;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 6, right: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.link, size: 17, color: kGold)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              gezeigt == null
                  ? '$welche in $wo und ${eine ? 'zählt' : 'zählen'} einmal. Entfernen nimmt sie aus allen Ordnern.'
                  : '$welche auch in $wo und ${eine ? 'zählt' : 'zählen'} einmal. Entfernen nimmt sie nur aus diesem Ordner.',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFFD7DBE0), height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  /// Entfernt Exemplare aus dem offenen Kartenblatt. War es das letzte, geht das Blatt zu.
  void _imBlattEntfernen(BuildContext ctx, StackedCard stack, List<CollectionEntry> weg, VoidCallback neuAufbauen) {
    final alle = weg.length >= stack.count;
    if (alle) Navigator.pop(ctx);
    widget.onEntfernen(weg, _folderFilter);
    if (!alle) neuAufbauen();
  }

  /// Sprache, Zustand und Tausch-Merker gleicher Exemplare aendern, auf Wunsch nur fuer einige.
  Future<void> _gruppeBearbeiten(
      BuildContext ctx, StackedCard stack, List<CollectionEntry> gruppe, VoidCallback neuAufbauen) async {
    final e = await AngabenBlatt.zeigen(
      ctx,
      spiel: widget.spiel,
      titel: stack.card.name,
      bisher: [for (final x in gruppe) x.angaben],
      exemplare: true,
    );
    if (e == null || !ctx.mounted) return;
    final gemeint = gruppe.take(e.anzahl).toList();
    if (e.entfernen) {
      _imBlattEntfernen(ctx, stack, gemeint, neuAufbauen);
      return;
    }
    widget.onAngaben({for (final x in gemeint) x: e.aenderung.auf(x.angaben)});
    neuAufbauen();
  }

  Widget _detailBlatt(BuildContext ctx, StackedCard angetippt, VoidCallback neuAufbauen) {
    final exemplare = _exemplare(angetippt.card.id);
    // Waehrend das Blatt nach dem letzten Entfernen zufaehrt, gibt es keine Exemplare mehr
    final stack = exemplare.isEmpty ? angetippt : _stapel(exemplare);
    final card = stack.card;
    final price = card.price;
    final hatPreis = stack.unitPrice > 0;

    return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => FullScreenCard.show(ctx, card),
                    child: Stack(
                      children: [
                        CardImage(card: card, width: 120, radius: BorderRadius.circular(10)),
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(Icons.zoom_in, size: 16, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(card.name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                            ),
                            if (widget.wunschliste != null)
                              WunschStern(wunschliste: widget.wunschliste!, card: card),
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (card.nameDe != null)
                          Text(card.nameDe!, style: const TextStyle(color: Color(0xFFD7DBE0), fontSize: 12.5)),
                        if (card is DruckKarte) ...[
                          Text('${card.kurzzeile} · ${card.typText}', style: const TextStyle(color: kDim, fontSize: 12.5)),
                          Text(card.set.name, style: const TextStyle(color: kDim, fontSize: 12.5)),
                        ] else
                          Text('${card.id} · ${card.rarity} · ${card.cardType}',
                              style: const TextStyle(color: kDim, fontSize: 12.5)),
                        if (card.jpOnly) ...[
                          const SizedBox(height: 10),
                          const Chip2('nur auf Japanisch erschienen', fontSize: 10.5),
                        ],
                        const SizedBox(height: 10),
                        Text(hatPreis ? formatEuro(stack.unitPrice) : 'kein Preis',
                            style: TextStyle(color: hatPreis ? kGold : kDim, fontWeight: FontWeight.bold, fontSize: 20)),
                        if (hatPreis)
                          Text(
                            'Cardmarket ${price?.basisLabel ?? 'Trend'} · Stand '
                            '${widget.priceAsOf.isEmpty ? (price?.asOf ?? '') : widget.priceAsOf}',
                            style: const TextStyle(color: kDim, fontSize: 11),
                          )
                        else
                          Text(
                              widget.versionenVon(card).isEmpty && !widget.spiel.istOnePiece
                                  ? 'Cardmarket nennt für diesen Druck gerade keinen Preis.'
                                  : 'Wähle unten die Cardmarket-Version.',
                              style: const TextStyle(color: kDim, fontSize: 11)),
                        if (stack.count > 1 && hatPreis)
                          Text('zusammen ${formatEuro(stack.totalValue)}',
                              style: const TextStyle(color: kDim, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
              _anzahlZeile(ctx, stack, neuAufbauen),
              CardmarketAngebote(karte: card, versionen: widget.versionenVon(card), wahl: widget.wahlVon(card)),
              if (widget.zielpreise != null)
                ZielpreisZeile(zielpreise: widget.zielpreise!, karte: card, preis: stack.unitPrice),
              _motivAbschnitt(ctx, stack),
              _versionenAbschnitt(ctx, stack),
              if (widget.historyStore != null)
                KartenPreisVerlauf(
                  card: card,
                  store: widget.historyStore!,
                  eigeneWahl: widget.wahlVon(card) != null,
                ),
              if (card.effect.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(card.effect, style: const TextStyle(color: Color(0xFFD7DBE0), fontSize: 12, height: 1.45)),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        widget.onEntfernen(stack.entries, _folderFilter);
                      },
                      icon: const Icon(Icons.delete_outline, size: 18),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF8A8A),
                        backgroundColor: kChip,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      label: Text(
                        stack.entries.every((e) => bleibtAnderswo(e, _folderFilter))
                            ? 'Aus Ordner nehmen'
                            : stack.count > 1
                                ? 'Alle ${stack.count} entfernen'
                                : 'Entfernen',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => FullScreenCard.show(ctx, card),
                      icon: const Icon(Icons.zoom_in, size: 18),
                      style: TextButton.styleFrom(
                        foregroundColor: kDim,
                        backgroundColor: kChip,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      label: const Text('Vergrößern'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
    );
  }
}
