import 'package:flutter/material.dart';

import 'card_model.dart';
import 'card_versions.dart';
import 'cardmarket_link.dart';
import 'collection_store.dart';
import 'export_blatt.dart';
import 'line_chart.dart';
import 'price_history.dart';
import 'widgets.dart';
import 'wishlist.dart';
import 'wishlist_view.dart';

/// Ein Eintrag der Sammlung: eine Karte, wie oft sie gescannt wurde und in welchem Ordner.
class CollectionEntry {
  final OpCard card;
  final String folderId;
  final String how;
  final DateTime at;

  CollectionEntry({required this.card, required this.folderId, required this.how, required this.at});

  StoredScan toStored() => StoredScan(cardId: card.id, folderId: folderId, how: how, at: at);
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
  final List<CollectionEntry> entries;
  final List<ScanFolder> folders;
  final void Function(OpCard card, String folderId) onRemoveOne;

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

  /// Sucht gezielt nach einer neuen App-Version.
  final VoidCallback? onCheckUpdate;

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

  /// true, wenn die gespeicherte Sammlung beim Start nicht gelesen werden konnte.
  final bool loadFailed;

  /// Preisverlaeufe fuer die Kurve in den Kartendetails. Ohne ihn keine Kurve.
  final HistoryStore? historyStore;

  /// Fuer den Stern in den Kartendetails - etwa, um weitere Exemplare zu suchen.
  final Wunschliste? wunschliste;

  /// Oeffnet die Preisaenderungen der Sammlung. Null = kein Knopf.
  final VoidCallback? onPreisaenderungen;

  /// Meldungen des Preisalarms, die der Nutzer noch nicht gesehen hat.
  final int neueMeldungen;

  const CollectionView({
    super.key,
    required this.entries,
    required this.folders,
    this.loadFailed = false,
    this.historyStore,
    this.wunschliste,
    this.onPreisaenderungen,
    this.neueMeldungen = 0,
    required this.onRemoveOne,
    required this.onSwitchArtwork,
    required this.variantsOf,
    required this.onManageFolders,
    required this.onImport,
    this.onKarteSuchen,
    this.onCheckUpdate,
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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<StackedCard> get _stacked {
    final filtered = widget.entries.where((e) {
      if (_folderFilter != null && e.folderId != _folderFilter) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return e.card.name.toLowerCase().contains(q) ||
          e.card.id.toLowerCase().contains(q) ||
          e.card.setCode.toLowerCase().contains(q) ||
          // "op18" findet auch Karten aus dem OP-18-Display mit fremder Nummer
          e.card.produktSets.any((s) => s.toLowerCase().contains(q)) ||
          e.card.cardType.toLowerCase().contains(q);
    });

    final byCard = <String, List<CollectionEntry>>{};
    for (final e in filtered) {
      byCard.putIfAbsent(e.card.id, () => []).add(e);
    }
    final stacks = byCard.values
        .map((list) => StackedCard(list.first.card, list, widget.priceOf(list.first.card)))
        .toList();

    switch (_sort) {
      case SortMode.neueste:
        stacks.sort((a, b) => b.entries
            .map((e) => e.at)
            .reduce((x, y) => x.isAfter(y) ? x : y)
            .compareTo(a.entries.map((e) => e.at).reduce((x, y) => x.isAfter(y) ? x : y)));
        break;
      case SortMode.name:
        stacks.sort((a, b) => a.card.name.toLowerCase().compareTo(b.card.name.toLowerCase()));
        break;
      case SortMode.set:
        stacks.sort((a, b) {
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
    final stacks = _stacked;
    final totalCards = stacks.fold<int>(0, (s, x) => s + x.count);
    final totalValue = stacks.fold<double>(0, (s, x) => s + x.totalValue);

    return Column(
      children: [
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
      ],
    );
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
            onPressed: onTap,
          ),
        ),
      );

  Widget _header(int totalCards, double totalValue, List<StackedCard> stacks) {
    final distinct = stacks.length;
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
          Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '$totalCards', style: const TextStyle(color: kGold, fontWeight: FontWeight.bold, fontSize: 18)),
                  TextSpan(text: ' Karten · $distinct verschiedene', style: const TextStyle(fontSize: 13, color: kDim)),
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
                },
                itemBuilder: (_) => [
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
                      widget.appVersion.isEmpty ? 'One Piece Scanner' : 'One Piece Scanner ${widget.appVersion}',
                      style: const TextStyle(fontSize: 12, color: kDim),
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Haengt an der GESAMTEN Sammlung, nicht an der gefilterten Ansicht - sonst waeren
          // die Knoepfe genau dann weg, wenn ein Filter nichts findet.
          if (widget.entries.isNotEmpty)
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
                  _aktion(Icons.ios_share, 'Exportieren', _exportieren,
                      tooltip: 'Als Datei speichern oder teilen – für Cardmarket, Excel oder als Sicherung'),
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
        onSelected: (_) => setState(() => _folderFilter = id),
      ),
    );
  }

  Widget _emptyState() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _query.isNotEmpty
                    ? 'Nichts gefunden für „$_query".'
                    : 'Noch keine Karten in diesem Ordner.\nWechsle zum Scannen-Tab und halte eine Karte vor die Kamera.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: kDim, fontSize: 13.5, height: 1.5),
              ),
              // Nur wenn die Sammlung wirklich leer ist - nicht, wenn bloss der
              // Filter nichts findet. Das ist die Lage nach einer Neuinstallation.
              if (_query.isEmpty && widget.entries.isEmpty) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: widget.onImport,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('Sicherung wiederherstellen oder Liste einlesen'),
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
    return GestureDetector(
      onTap: () => _showDetails(stack),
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
          Text(stack.card.id, style: const TextStyle(fontSize: 10, color: kDim)),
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

  // ------------------------------------------------------------ Motive und Versionen

  /// Alle Motive dieser Nummer als Bilder - Normalversion, Parallelen, Nachdrucke, jeweils
  /// mit dem Produkt, aus dem sie stammen. Antippen stellt das Exemplar um.
  Widget _motivAbschnitt(BuildContext ctx, StackedCard stack) {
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
    if (stack.count > 1) {
      final alle = await showDialog<bool>(
        context: ctx,
        builder: (d) => AlertDialog(
          backgroundColor: kSurface,
          title: const Text('Welche Exemplare?'),
          content: Text('Du hast ${stack.count} Exemplare von ${stack.card.name}. '
              'Sollen alle das Motiv „${ziel.motivName}" bekommen oder nur eins?'),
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
            AngeboteSymbol(key: ValueKey('angebote-${v.idProduct}'), version: v, nummer: stack.card.baseId),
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

  void _showDetails(StackedCard stack) {
    final card = stack.card;
    final price = card.price;
    final hatPreis = stack.unitPrice > 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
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
                        Text('${card.id} · ${card.rarity} · ${card.cardType}',
                            style: const TextStyle(color: kDim, fontSize: 12.5)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Chip2('×${stack.count} in der Sammlung',
                                background: kAccent, foreground: Colors.white, fontSize: 11),
                            if (card.jpOnly)
                              const Chip2('nur auf Japanisch erschienen', fontSize: 10.5),
                          ],
                        ),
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
                          const Text('Wähle unten die Cardmarket-Version.', style: TextStyle(color: kDim, fontSize: 11)),
                        if (stack.count > 1 && hatPreis)
                          Text('zusammen ${formatEuro(stack.totalValue)}',
                              style: const TextStyle(color: kDim, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
              CardmarketAngebote(karte: card, versionen: widget.versionenVon(card), wahl: widget.wahlVon(card)),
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
                        widget.onRemoveOne(card, stack.entries.first.folderId);
                      },
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF8A8A),
                        backgroundColor: kChip,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      label: Text(stack.count > 1 ? 'Eine entfernen' : 'Entfernen'),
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
      ),
    );
  }
}
