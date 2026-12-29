import 'package:flutter/material.dart';

import 'ausgaben_wahl.dart';
import 'card_model.dart';
import 'card_versions.dart';
import 'cardmarket_link.dart';
import 'druck_karte.dart';
import 'line_chart.dart';
import 'price_history.dart';
import 'set_progress.dart';
import 'spiel.dart';
import 'widgets.dart';
import 'wishlist.dart';
import 'wishlist_view.dart';
import 'zielpreis.dart';
import 'zielpreis_view.dart';

/// Was die Kartenansichten ausserhalb der Sammlung brauchen - der Reiter "Karten" und die
/// Preisaenderungen. Wird in main.dart bei jedem Aufbau neu gebaut; die Funktionen lesen
/// den jeweils aktuellen Stand.
class KartenUmgebung {
  final Spiel spiel;
  final List<OpCard> katalog;

  /// Prueft Karten gegen eine Suchanfrage. Null = die Suche von One Piece.
  final bool Function(OpCard karte) Function(String anfrage)? sucheNach;

  /// Alle Motive derselben Nummer.
  final List<OpCard> Function(OpCard karte) motiveVon;

  /// Geltender Einzelpreis (gewaehlte Version, sonst Tagespreis, sonst Katalog).
  final double Function(OpCard karte) preisVon;

  /// Alle Cardmarket-Versionen der Nummer, guenstigste zuerst.
  final List<KartenVersion> Function(OpCard karte) versionenVon;

  /// Wie viele Exemplare genau dieses Motivs in der Sammlung liegen.
  final int Function(OpCard karte) besitzVon;

  /// Eigene Versionswahl (Cardmarket-Produktnummer) aus der Sammlung, sonst null. Damit
  /// oeffnet "Angebote aus Deutschland" dieselbe Version, deren Preis angezeigt wird.
  final int? Function(OpCard karte)? wahlVon;

  final HistoryStore? historyStore;
  final Wunschliste? wunschliste;
  final Zielpreise? zielpreise;
  final Map<String, SetInfo> setInfos;

  /// Stand der Preisdaten, z.B. "2026-12-19".
  final String preisStand;

  /// Aendert sich, sobald sich Sammlung oder Preise aendern - zum Zwischenspeichern.
  final int stand;

  /// Oeffnet "Anzahl und Ordner" und nimmt die Karte auf. Null = kein Knopf.
  final Future<void> Function(OpCard karte)? hinzufuegen;

  const KartenUmgebung({
    this.spiel = Spiel.onePiece,
    required this.katalog,
    this.sucheNach,
    required this.motiveVon,
    required this.preisVon,
    required this.versionenVon,
    required this.besitzVon,
    this.wahlVon,
    this.historyStore,
    this.wunschliste,
    this.zielpreise,
    this.setInfos = const {},
    this.preisStand = '',
    this.stand = 0,
    this.hinzufuegen,
  });

  /// Name des Sets fuer die Anzeige: "OP18 · The Dominance of God".
  String setName(String code) {
    final name = setInfos[code]?.anzeigename;
    return name == null || name == code ? code : '$code · $name';
  }
}

/// Kartendetails fuer eine beliebige Karte des Katalogs - ob in der Sammlung oder nicht.
///
/// Anders als die Details in der Sammlung wird hier nichts umgestellt: Motive und
/// Cardmarket-Versionen stehen zum Ansehen da, Aufnehmen geht ueber "Zur Sammlung".
class KartenDetails {
  static Future<void> zeigen(BuildContext context, OpCard karte, KartenUmgebung umgebung) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: kSurface,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => _KartenDetailsBlatt(start: karte, u: umgebung),
      );
}

class _KartenDetailsBlatt extends StatefulWidget {
  final OpCard start;
  final KartenUmgebung u;

  const _KartenDetailsBlatt({required this.start, required this.u});

  @override
  State<_KartenDetailsBlatt> createState() => _KartenDetailsBlattState();
}

class _KartenDetailsBlattState extends State<_KartenDetailsBlatt> {
  late OpCard _karte = widget.start;

  KartenUmgebung get u => widget.u;

  @override
  Widget build(BuildContext context) {
    final k = _karte;
    final preis = u.preisVon(k);
    final besitz = u.besitzVon(k);
    final spiel = k.spiel, kosten = k.costLife;
    final werte = [
      if (k.colors.isNotEmpty) k.farbText,
      if (kosten != null && (spiel.istOnePiece || kosten > 0))
        '${spiel.istOnePiece && k.cardType.toUpperCase() == 'LEADER' ? 'Leben' : spiel.kostenWort} $kosten',
      if (k.power != null) 'Stärke ${k.power}',
      if (k.counter != null) 'Counter +${k.counter}',
    ];

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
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
                    onTap: () => FullScreenCard.show(context, k),
                    child: CardImage(card: k, width: 120, radius: BorderRadius.circular(10)),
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
                              child: Text(k.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                            ),
                            if (u.wunschliste != null) WunschStern(wunschliste: u.wunschliste!, card: k),
                          ],
                        ),
                        if (k.nameDe != null)
                          Text(k.nameDe!, style: const TextStyle(color: Color(0xFFD7DBE0), fontSize: 12.5)),
                        const SizedBox(height: 4),
                        Text(
                          '${k.kurzzeile} · ${spiel.vieleAusgaben ? k.typText : spiel.typName(k.cardType)}',
                          style: const TextStyle(color: kDim, fontSize: 12.5),
                        ),
                        if (werte.isNotEmpty)
                          Text(werte.join(' · '), style: const TextStyle(color: kDim, fontSize: 12)),
                        if (k.produkt != null)
                          Text(k.produkt!, style: const TextStyle(color: kDim, fontSize: 11.5)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (besitz > 0)
                              Chip2('×$besitz in deiner Sammlung',
                                  background: kAccent, foreground: Colors.white, fontSize: 11),
                            if (k.jpOnly) const Chip2('nur auf Japanisch erschienen', fontSize: 10.5),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(preis > 0 ? formatEuro(preis) : 'kein Preis',
                            style: TextStyle(color: preis > 0 ? kGold : kDim, fontWeight: FontWeight.bold, fontSize: 20)),
                        if (preis > 0)
                          Text('Cardmarket Trend · Stand ${u.preisStand.isEmpty ? (k.price?.asOf ?? '') : u.preisStand}',
                              style: const TextStyle(color: kDim, fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
              CardmarketAngebote(karte: k, versionen: u.versionenVon(k), wahl: u.wahlVon?.call(k)),
              if (u.zielpreise != null) ZielpreisZeile(zielpreise: u.zielpreise!, karte: k, preis: preis),
              _ausgaben(k),
              _motive(k),
              _versionen(k),
              if (u.historyStore != null) KartenPreisVerlauf(key: ValueKey(k.id), card: k, store: u.historyStore!),
              if (k.effect.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(k.effect.replaceAll('<br>', '\n'),
                    style: const TextStyle(color: Color(0xFFD7DBE0), fontSize: 12, height: 1.45)),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (u.hinzufuegen != null)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          await u.hinzufuegen!(k);
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(Icons.add, size: 18),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                        label: const Text('Zur Sammlung'),
                      ),
                    ),
                  if (u.hinzufuegen != null) const SizedBox(width: 10),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => FullScreenCard.show(context, k),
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

  /// Bei Spielen mit vielen Ausgaben: Knopf zur Liste aller Drucke dieser Karte.
  Widget _ausgaben(OpCard k) {
    if (k is! DruckKarte || !k.spiel.vieleAusgaben) return const SizedBox.shrink();
    final drucke = k.karte.drucke;
    if (drucke.length < 2) return const SizedBox.shrink();
    final preise = [for (final d in drucke) u.preisVon(d)].where((p) => p > 0).toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
        onPressed: () async {
          final wahl = await AusgabenWahl.zeigen(
            context,
            karte: k,
            preisVon: u.preisVon,
            besitzVon: u.besitzVon,
            titel: 'Alle Ausgaben',
          );
          if (wahl != null && mounted) setState(() => _karte = wahl);
        },
        icon: const Icon(Icons.layers_outlined, size: 18),
        label: Text('${drucke.length} Ausgaben${preise.isEmpty ? '' : ' · ab ${formatEuro(preise.first)}'}'),
      ),
    );
  }

  /// Die anderen Motive derselben Nummer - Antippen zeigt deren Details.
  Widget _motive(OpCard k) {
    final motive = [...u.motiveVon(k)]..sort((a, b) => a.motivIndex.compareTo(b.motivIndex));
    if (motive.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k.spiel.vieleAusgaben ? 'Normal und ${k.spiel.foilName}' : '${motive.length} Motive dieser Nummer',
              style: const TextStyle(fontSize: 12, color: kDim, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: motive.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final m = motive[i];
                final aktuell = m.id == k.id;
                final p = u.preisVon(m);
                return GestureDetector(
                  onTap: aktuell ? null : () => setState(() => _karte = m),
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
                          child: CardImage(card: m, width: 62, radius: BorderRadius.circular(5)),
                        ),
                        const SizedBox(height: 4),
                        Text(m.motivName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 10.5, fontWeight: FontWeight.w600, color: aktuell ? kGold : Colors.white)),
                        Text(p > 0 ? formatEuro(p) : '–', style: const TextStyle(fontSize: 10, color: kDim)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Alle Cardmarket-Versionen der Nummer, nach Ausgabe - zum Vergleichen der Preise.
  Widget _versionen(OpCard k) {
    final versionen = u.versionenVon(k);
    if (versionen.length < 2) return const SizedBox.shrink();
    final motive = {for (final m in u.motiveVon(k)) m.motivIndex: m};
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${versionen.length} Versionen auf Cardmarket',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            for (final gruppe in nachAusgabe(versionen, k)) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 2),
                child: Text(gruppe.ausgabe,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFD7DBE0))),
              ),
              for (final v in gruppe.versionen)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: () {
                          final m = v.motive.map((i) => motive[i]).whereType<OpCard>().firstOrNull;
                          return m == null ? null : CardImage(card: m, width: 22, radius: BorderRadius.circular(3));
                        }(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            ...v.motive.map((i) => motive[i]?.motivName).whereType<String>(),
                            if (v.istStandardFuer(k)) 'dieses Motiv',
                          ].join(' · '),
                          style: TextStyle(fontSize: 11.5, color: v.istStandardFuer(k) ? Colors.white : kDim),
                        ),
                      ),
                      Text(formatEuro(v.preis),
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: v.istStandardFuer(k) ? kGold : Colors.white)),
                      AngeboteSymbol(
                          key: ValueKey('angebote-${v.idProduct}'), version: v, nummer: k.baseId, spiel: k.spiel),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 6),
            const Text(
              'Welche du hast, stellst du in der Sammlung in den Kartendetails ein. '
              'Das Pfeil-Symbol zeigt die Angebote einer Version aus Deutschland.',
              style: TextStyle(fontSize: 10.5, color: kDim, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
