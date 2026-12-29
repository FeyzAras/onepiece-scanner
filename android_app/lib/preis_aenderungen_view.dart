import 'dart:async';

import 'package:flutter/material.dart';

import 'card_model.dart';
import 'card_versions.dart';
import 'collection_view.dart';
import 'karten_details.dart';
import 'karten_view.dart' show euroLesen;
import 'line_chart.dart' show datumKurz;
import 'preis_aenderungen.dart';
import 'preis_alarm.dart';
import 'price_history.dart';
import 'spiel.dart';
import 'widgets.dart';
import 'zielpreis.dart';
import 'zielpreis_view.dart';

const _rot = Color(0xFFFF8A8A);

/// "+1,50 €" bzw. "−0,50 €"
String mitVorzeichen(double betrag) => (betrag * 100).round() > 0 ? '+${formatEuro(betrag)}' : formatEuro(betrag);

/// Seite "Preisaenderungen": welche Karten der Sammlung teurer oder guenstiger wurden -
/// ueber 1, 7 oder 30 Tage, mit frei waehlbarer Spanne. Dazu die Einstellungen des
/// Preisalarms, die Zielpreise und was zuletzt gemeldet wurde.
class PreisAenderungenSeite extends StatefulWidget {
  final Spiel spiel;
  final List<CollectionEntry> sammlung;
  final HistoryStore historyStore;
  final int? Function(OpCard karte) wahlVon;
  final List<KartenVersion> Function(OpCard karte) versionenVon;

  /// Zum Oeffnen der Kartendetails. Null = Zeilen sind nicht antippbar.
  final KartenUmgebung? umgebung;

  final PreisAlarmEinstellungen alarm;

  /// Speichert geaenderte Einstellungen (in main.dart: Datei, Vergleichsstand, Planung).
  final Future<void> Function(PreisAlarmEinstellungen neu) onAlarmAendern;

  final PreisAlarmDateien dateien;

  /// Null = ohne Abschnitt "Zielpreise".
  final Zielpreise? zielpreise;
  final OpCard? Function(String id)? karteVon;

  const PreisAenderungenSeite({
    super.key,
    this.spiel = Spiel.onePiece,
    required this.sammlung,
    required this.historyStore,
    required this.wahlVon,
    required this.versionenVon,
    required this.alarm,
    required this.onAlarmAendern,
    required this.dateien,
    this.zielpreise,
    this.karteVon,
    this.umgebung,
  });

  static Future<void> oeffnen(BuildContext context, PreisAenderungenSeite seite) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => seite));

  @override
  State<PreisAenderungenSeite> createState() => _PreisAenderungenSeiteState();
}

class _PreisAenderungenSeiteState extends State<PreisAenderungenSeite> {
  int _tage = 7;
  AenderungsFilter _filter = const AenderungsFilter();
  AenderungsSortierung _sortierung = AenderungsSortierung.betrag;

  Map<String, SetHistory>? _historien;
  bool _laedt = true;
  late PreisAlarmEinstellungen _alarm = widget.alarm;
  List<PreisMeldung> _meldungen = const [];
  bool _alleMeldungen = false;
  bool _alleZiele = false;

  /// Duerfen Mitteilungen erscheinen? null = unbekannt. Nach einer Neuinstallation sind die
  /// Zielpreise ueber die Sicherung wieder da, die Erlaubnis aber nicht.
  bool? _erlaubt;
  late final AppLifecycleListener _lebenszyklus;

  /// Karten der Sammlung mit Anzahl - ohne die mit eigener Versionswahl.
  late final Map<OpCard, int> _bestand;

  /// Karten, deren gewaehlte Version nicht die automatische ist. Ihr Verlauf ist nicht
  /// gespeichert - die Liste wuerde sonst den Preis einer anderen Version zeigen.
  late final int _eigeneVersion;

  @override
  void initState() {
    super.initState();
    final jeId = <String, ({OpCard karte, int anzahl})>{};
    for (final e in widget.sammlung) {
      final b = jeId[e.card.id];
      jeId[e.card.id] = (karte: b?.karte ?? e.card, anzahl: (b?.anzahl ?? 0) + 1);
    }
    final bestand = <OpCard, int>{};
    var eigene = 0;
    for (final z in jeId.values) {
      final wahl = widget.wahlVon(z.karte);
      if (wahl != null && widget.versionenVon(z.karte).any((v) => v.idProduct == wahl && !v.istStandardFuer(z.karte))) {
        eigene++;
        continue;
      }
      bestand[z.karte] = z.anzahl;
    }
    _bestand = bestand;
    _eigeneVersion = eigene;
    unawaited(_laden());
    unawaited(_meldungenLaden());
    unawaited(_erlaubnisPruefen());
    // Zurueck aus den Android-Einstellungen
    _lebenszyklus = AppLifecycleListener(onResume: () => unawaited(_erlaubnisPruefen()));
  }

  @override
  void dispose() {
    _lebenszyklus.dispose();
    super.dispose();
  }

  Future<void> _erlaubnisPruefen() async {
    final ok = await PreisAlarmKanal.erlaubt();
    if (mounted && ok != _erlaubt) setState(() => _erlaubt = ok);
  }

  /// Android fragt nur ein paar Mal nach; danach geht es nur noch ueber die Einstellungen.
  Future<void> _erlauben() async {
    if (!await PreisAlarmKanal.erlaubnisAnfragen()) await PreisAlarmKanal.einstellungenOeffnen();
    await _erlaubnisPruefen();
  }

  Future<void> _laden({bool erzwingen = false}) async {
    // Beim ersten Laden steht _laedt schon - kein setState aus initState heraus
    if (!_laedt) setState(() => _laedt = true);
    final codes = _bestand.keys.map((k) => k.id.split('-').first).toSet();
    final h = await widget.historyStore.ladenMehrere(codes, erzwingen: erzwingen);
    if (!mounted) return;
    setState(() {
      _historien = h;
      _laedt = false;
    });
  }

  Future<void> _meldungenLaden() async {
    final m = await widget.dateien.meldungen();
    if (!mounted) return;
    setState(() => _meldungen = m);
    // Was hier steht, gilt als gesehen
    if (m.isNotEmpty) {
      try {
        await widget.dateien.gesehenSetzen(m.first.datum);
      } catch (_) {
        // dann zaehlt es beim naechsten Mal noch als neu
      }
    }
  }

  AenderungsBericht get _bericht {
    final h = _historien;
    if (h == null) return AenderungsBericht.leer;
    return PreisAenderungen.berechnen(
      bestand: _bestand,
      historien: h,
      tage: _tage,
      // Die falsch zugeordneten Preise von frueher gab es nur bei One Piece
      fruehestens: widget.spiel.istOnePiece ? kPreiseVerlaesslichAb : '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final bericht = _bericht;
    final liste = PreisAenderungen.auswaehlen(bericht.aenderungen, _filter, _sortierung);
    final auffaellig = bericht.aenderungen.where((a) => a.differenz.abs() * 100 >= _alarm.schwelleCent - 0.5).length;

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kSurface,
        title: const Text('Preisänderungen'),
        actions: [
          IconButton(
            tooltip: 'Sortieren',
            icon: const Icon(Icons.sort),
            onPressed: _sortierungWaehlen,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _laden(erzwingen: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
          children: [
            _alarmKachel(),
            if (widget.zielpreise case final ziele?)
              ListenableBuilder(listenable: ziele, builder: (context, _) => _zielAbschnitt(ziele)),
            if (_meldungen.isNotEmpty) _gemeldet(),
            const SizedBox(height: 14),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 1, label: Text('1 Tag')),
                ButtonSegment(value: 7, label: Text('7 Tage')),
                ButtonSegment(value: 30, label: Text('30 Tage')),
              ],
              selected: {_tage},
              onSelectionChanged: (s) => setState(() => _tage = s.first),
            ),
            const SizedBox(height: 10),
            if (_laedt && _historien == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _zusammenfassung(bericht, auffaellig),
              const SizedBox(height: 8),
              _filterLeiste(),
              const SizedBox(height: 6),
              if (liste.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    bericht.aenderungen.isEmpty
                        ? (_bestand.isEmpty
                            ? 'In deiner Sammlung liegen noch keine Karten mit Preisverlauf.'
                            : 'Für diesen Zeitraum gibt es noch keine Vergleichswerte.')
                        : 'Keine Karte passt zu den Filtern.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kDim, fontSize: 13),
                  ),
                )
              else
                for (final a in liste) _zeile(a),
              _fussnoten(bericht),
            ],
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ Preisalarm

  Widget _alarmKachel() {
    final an = _alarm.an;
    return Material(
      color: kRow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _alarmEinstellen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              Icon(an ? Icons.notifications_active : Icons.notifications_off_outlined, color: an ? kGold : kDim),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      an ? 'Preisalarm an · ab ${formatEuro(_alarm.schwelle)} je Karte' : 'Preisalarm aus',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      an
                          ? 'Mitteilung, wenn eine Karte deiner Sammlung um so viel '
                              '${_alarm.auchFallend ? 'teurer oder günstiger' : 'teurer'} wird.'
                          : 'Einschalten, um eine Mitteilung zu bekommen, sobald eine Karte deutlich teurer wird.',
                      style: const TextStyle(fontSize: 11.5, color: kDim, height: 1.3),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: kDim),
            ],
          ),
        ),
      ),
    );
  }

  /// Alle Karten mit Zielpreis, erreichte zuerst. Antippen aendert das Ziel.
  Widget _zielAbschnitt(Zielpreise ziele) {
    final preisVon = widget.umgebung?.preisVon;
    final zeilen = [
      for (final MapEntry(key: id, value: ziel) in ziele.eintraege.entries)
        if (widget.karteVon?.call(id) case final karte?)
          (karte: karte, ziel: ziel, preis: preisVon?.call(karte) ?? 0.0),
    ]..sort((a, b) {
        final ea = a.ziel.erreicht(a.preis), eb = b.ziel.erreicht(b.preis);
        return ea == eb ? a.karte.name.compareTo(b.karte.name) : (ea ? -1 : 1);
      });
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flag_outlined, size: 16, color: kGold),
              const SizedBox(width: 6),
              Text('Zielpreise${zeilen.isEmpty ? '' : ' · ${zeilen.length}'}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          if (zeilen.isEmpty)
            const Text(
              'Für eine einzelne Karte: In den Kartendetails „Zielpreis setzen" antippen. Du bekommst eine '
              'Mitteilung, wenn sie unter oder über deinen Betrag geht.',
              style: TextStyle(fontSize: 11.5, color: kDim, height: 1.3),
            )
          else if (_erlaubt == false)
            Row(
              children: [
                const Icon(Icons.notifications_off_outlined, size: 15, color: _rot),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('Mitteilungen sind für die App noch nicht erlaubt.', style: TextStyle(fontSize: 11.5, color: _rot)),
                ),
                TextButton(onPressed: _erlauben, child: const Text('Erlauben', style: TextStyle(fontSize: 12))),
              ],
            ),
          for (final z in _alleZiele ? zeilen : zeilen.take(3))
            InkWell(
              onTap: () async {
                await ZielpreisBlatt.zeigen(context, zielpreise: ziele, karte: z.karte, preis: z.preis);
                await _erlaubnisPruefen();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    CardImage(card: z.karte, width: 28, radius: BorderRadius.circular(3)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${z.karte.name} · ${z.karte.spiel.istOnePiece ? z.karte.id : z.karte.kurzzeile}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          Text(z.ziel.text, style: const TextStyle(fontSize: 11, color: kDim)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(z.preis > 0 ? formatEuro(z.preis) : 'kein Preis',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        if (z.ziel.erreicht(z.preis)) const Text('erreicht', style: TextStyle(fontSize: 11, color: kOk)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (zeilen.length > 3)
            TextButton(
              onPressed: () => setState(() => _alleZiele = !_alleZiele),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              child: Text(_alleZiele ? 'weniger' : 'alle ${zeilen.length} anzeigen', style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Future<void> _alarmEinstellen() async {
    final neu = await showModalBottomSheet<PreisAlarmEinstellungen>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => PreisAlarmBlatt(start: _alarm, spiel: widget.spiel),
    );
    if (neu == null || !mounted) return;
    setState(() => _alarm = neu);
    try {
      await widget.onAlarmAendern(neu);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Preisalarm ließ sich nicht speichern: $e')));
      }
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(neu.an
          ? 'Preisalarm an: ab ${formatEuro(neu.schwelle)} je Karte. Geprüft wird alle 6 Stunden.'
          : 'Preisalarm aus.'),
    ));
  }

  Widget _gemeldet() {
    final zeigen = _alleMeldungen ? _meldungen : _meldungen.take(3).toList();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.campaign_outlined, size: 16, color: kGold),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('Zuletzt gemeldet', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: () async {
                  await widget.dateien.meldungenLoeschen();
                  if (mounted) setState(() => _meldungen = const []);
                },
                style: TextButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 8)),
                child: const Text('leeren', style: TextStyle(fontSize: 11.5, color: kDim)),
              ),
            ],
          ),
          for (final m in zeigen)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${m.name} · ${m.id}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                        // Preise und Tage in derselben Reihenfolge: "0,20 € → 1,40 € · 15.12. → 18.12."
                        Text(
                            m.ziel != null
                                ? 'Zielpreis ${m.ziel!.text} erreicht · ${datumKurz(m.datum)}'
                                : '${formatEuro(m.vorher)} → ${formatEuro(m.jetzt)} · '
                                    '${m.seit.isEmpty ? datumKurz(m.datum) : '${datumKurz(m.seit)} → ${datumKurz(m.datum)}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: kDim)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (m.ziel != null)
                    Text(formatEuro(m.jetzt),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kGold))
                  else
                    Text(mitVorzeichen(m.differenz),
                        style:
                            TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: m.differenz >= 0 ? kOk : _rot)),
                ],
              ),
            ),
          if (_meldungen.length > 3)
            TextButton(
              onPressed: () => setState(() => _alleMeldungen = !_alleMeldungen),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              child: Text(_alleMeldungen ? 'weniger' : 'alle ${_meldungen.length} anzeigen',
                  style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Liste

  Widget _zusammenfassung(AenderungsBericht b, int auffaellig) {
    if (b.bis == null) return const SizedBox.shrink();
    final summe = b.summe;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Vergleich ${datumKurz(b.seit ?? b.bis!)} → ${datumKurz(b.bis!)}',
              style: const TextStyle(fontSize: 12, color: kDim)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '▲ ${b.gestiegen} teurer', style: const TextStyle(color: kOk, fontWeight: FontWeight.w600)),
                  const TextSpan(text: '   '),
                  TextSpan(text: '▼ ${b.gefallen} günstiger', style: const TextStyle(color: _rot, fontWeight: FontWeight.w600)),
                ]), style: const TextStyle(fontSize: 13.5)),
              ),
              Text(mitVorzeichen(summe),
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold, color: (summe * 100).round() >= 0 ? kOk : _rot)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Wertänderung aller ${b.aenderungen.fold<int>(0, (s, a) => s + a.anzahl)} Exemplare mit Vergleichswert'
            '${auffaellig > 0 ? ' · $auffaellig auffällig (ab ${formatEuro(_alarm.schwelle)})' : ''}',
            style: const TextStyle(fontSize: 11, color: kDim),
          ),
        ],
      ),
    );
  }

  Widget _filterLeiste() {
    final nurAuffaellig = _filter.mindestens != null;
    final spannen = [_filter.aenderungVon, _filter.aenderungBis, _filter.preisVon, _filter.preisBis].whereType<double>().length;
    // Umbrechen statt seitlich scrollen - jeder Filter bleibt sichtbar
    return Wrap(
        runSpacing: 6,
        children: [
          for (final r in Richtung.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(r.label, style: const TextStyle(fontSize: 12)),
                selected: _filter.richtung == r,
                showCheckmark: false,
                selectedColor: kAccent,
                backgroundColor: kRow,
                side: BorderSide.none,
                labelStyle: TextStyle(color: _filter.richtung == r ? Colors.white : kDim),
                onSelected: (_) => setState(() => _filter = _filter.mit(richtung: r)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              avatar: Icon(Icons.bolt, size: 15, color: nurAuffaellig ? const Color(0xFF241A00) : kGold),
              label: Text('ab ${formatEuro(_alarm.schwelle)}', style: const TextStyle(fontSize: 12)),
              tooltip: 'Nur auffällige Änderungen (Schwelle des Preisalarms)',
              selected: nurAuffaellig,
              showCheckmark: false,
              selectedColor: kGold,
              backgroundColor: kRow,
              side: BorderSide.none,
              labelStyle: TextStyle(color: nurAuffaellig ? const Color(0xFF241A00) : kDim),
              onSelected: (an) => setState(() => _filter = an
                  ? _filter.mit(mindestens: _alarm.schwelleCent / 100)
                  : _filter.mit(mindestensLoeschen: true)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InputChip(
              avatar: Icon(Icons.tune, size: 15, color: spannen > 0 ? const Color(0xFF241A00) : kDim),
              label: Text(spannen > 0 ? 'Spanne · $spannen' : 'Spanne', style: const TextStyle(fontSize: 12)),
              selected: spannen > 0,
              showCheckmark: false,
              selectedColor: kGold,
              backgroundColor: kRow,
              side: BorderSide.none,
              labelStyle: TextStyle(color: spannen > 0 ? const Color(0xFF241A00) : kDim),
              onPressed: _spanneWaehlen,
              onDeleted: spannen > 0 ? () => setState(() => _filter = _filter.mit(spannenLoeschen: true)) : null,
              deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFF241A00)),
            ),
          ),
          ActionChip(
            avatar: const Icon(Icons.sort, size: 15, color: kDim),
            label: Text(_sortierung.kurz, style: const TextStyle(fontSize: 12, color: kDim)),
            backgroundColor: kRow,
            side: BorderSide.none,
            onPressed: _sortierungWaehlen,
          ),
        ],
    );
  }

  Widget _zeile(PreisAenderung a) {
    final k = a.karte;
    final hoch = a.differenz > 0;
    final farbe = hoch ? kOk : (a.gleich ? kDim : _rot);
    final auffaellig = a.differenz.abs() * 100 >= _alarm.schwelleCent - 0.5;
    final prozent = a.prozent.abs() < 10 ? a.prozent.abs().toStringAsFixed(1).replaceAll('.', ',') : a.prozent.abs().toStringAsFixed(0);
    return InkWell(
      onTap: widget.umgebung == null ? null : () => KartenDetails.zeigen(context, k, widget.umgebung!),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            CardImage(card: k, width: 42, radius: BorderRadius.circular(5)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (auffaellig)
                        const Padding(
                          padding: EdgeInsets.only(right: 3),
                          child: Icon(Icons.bolt, size: 15, color: kGold),
                        ),
                      Flexible(
                        child: Text(k.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  Text('${k.spiel.istOnePiece ? '${k.id} · ${k.motivName}' : k.kurzzeile}${a.anzahl > 1 ? ' · ${a.anzahl}×' : ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
                  Text('${formatEuro(a.vorher)} → ${formatEuro(a.jetzt)}',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFD7DBE0))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(mitVorzeichen(a.differenz),
                    style: TextStyle(fontSize: 14, fontWeight: auffaellig ? FontWeight.w800 : FontWeight.w600, color: farbe)),
                Text('${hoch ? '+' : (a.gleich ? '' : '−')}$prozent %', style: TextStyle(fontSize: 11, color: farbe)),
                if (a.anzahl > 1)
                  Text('gesamt ${mitVorzeichen(a.differenzGesamt)}', style: const TextStyle(fontSize: 10.5, color: kDim)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _fussnoten(AenderungsBericht b) {
    final zeilen = <String>[
      if (b.gekappt)
        'Verglichen wird höchstens ab ${datumKurz(kPreiseVerlaesslichAb, mitJahr: true)} – '
            'davor waren einige Preise falsch zugeordnet.',
      if (b.ohneVergleich > 0)
        '${b.ohneVergleich} Karte${b.ohneVergleich == 1 ? '' : 'n'} ohne Vergleichswert '
            '(neu erschienen, ohne Cardmarket-Preis'
            '${widget.spiel.verlaufAbCent > 0 ? ' oder unter ${formatEuro(widget.spiel.verlaufAbCent / 100)} – für so günstige Karten gibt es keinen Verlauf' : ''}).',
      if (_eigeneVersion > 0)
        '$_eigeneVersion Karte${_eigeneVersion == 1 ? '' : 'n'} mit selbst gewählter Cardmarket-Version '
            'fehl${_eigeneVersion == 1 ? 't' : 'en'} hier: Gespeichert ist nur der Verlauf der automatischen Version. '
            'Der Preisalarm prüft sie trotzdem.',
      'Preise: Cardmarket-Trend, einmal am Tag aktualisiert. Zum Neuladen nach unten ziehen.',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final z in zeilen)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(z, style: const TextStyle(fontSize: 10.5, color: kDim, height: 1.35)),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Blaetter

  Future<void> _sortierungWaehlen() async {
    final wahl = await showModalBottomSheet<AenderungsSortierung>(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: RadioGroup<AenderungsSortierung>(
          groupValue: _sortierung,
          onChanged: (v) => Navigator.pop(ctx, v),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Sortieren nach', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              for (final s in AenderungsSortierung.values)
                RadioListTile<AenderungsSortierung>(
                  value: s,
                  activeColor: kGold,
                  title: Text(s.label, style: const TextStyle(fontSize: 14)),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (wahl != null) setState(() => _sortierung = wahl);
  }

  Future<void> _spanneWaehlen() async {
    final neu = await showModalBottomSheet<AenderungsFilter>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _SpannenBlatt(start: _filter),
    );
    if (neu != null) setState(() => _filter = neu);
  }
}

/// Spannen fuer Aenderung und Preis - so, wie der Nutzer sie eintippt.
class _SpannenBlatt extends StatefulWidget {
  final AenderungsFilter start;

  const _SpannenBlatt({required this.start});

  @override
  State<_SpannenBlatt> createState() => _SpannenBlattState();
}

class _SpannenBlattState extends State<_SpannenBlatt> {
  late final _aVon = TextEditingController(text: _zahl(widget.start.aenderungVon));
  late final _aBis = TextEditingController(text: _zahl(widget.start.aenderungBis));
  late final _pVon = TextEditingController(text: _zahl(widget.start.preisVon));
  late final _pBis = TextEditingController(text: _zahl(widget.start.preisBis));

  static String _zahl(double? v) => v == null ? '' : v.toStringAsFixed(2).replaceAll('.', ',').replaceAll('-', '−');

  @override
  void dispose() {
    for (final c in [_aVon, _aBis, _pVon, _pBis]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Spanne', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('Leer lassen heißt: offen. Beispiel: Änderung von 1 bis 10 € zeigt alles, '
                  'was um 1 bis 10 € teurer wurde; von −5 bis −0,50 € die Verlierer.',
                  style: TextStyle(fontSize: 11.5, color: kDim, height: 1.35)),
              const SizedBox(height: 14),
              const Text('Änderung je Karte (€)', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              _paar(_aVon, _aBis, mitVorzeichen: true),
              const SizedBox(height: 14),
              const Text('Heutiger Preis (€)', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              _paar(_pVon, _pBis),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _vorschlag('Bulk wird wertvoll', () {
                    _pVon.text = '1,00';
                    _aVon.text = '0,50';
                  }),
                  _vorschlag('über 5 € teurer', () => _aVon.text = '5,00'),
                  _vorschlag('über 1 € günstiger', () => _aBis.text = '−1,00'),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context, widget.start.mit(spannenLoeschen: true)),
                      child: const Text('Zurücksetzen'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(
                        context,
                        AenderungsFilter(
                          richtung: widget.start.richtung,
                          mindestens: widget.start.mindestens,
                          unveraenderte: widget.start.unveraenderte,
                          aenderungVon: euroLesen(_aVon.text, mitVorzeichen: true),
                          aenderungBis: euroLesen(_aBis.text, mitVorzeichen: true),
                          preisVon: euroLesen(_pVon.text),
                          preisBis: euroLesen(_pBis.text),
                        ),
                      ),
                      child: const Text('Anwenden'),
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

  Widget _paar(TextEditingController von, TextEditingController bis, {bool mitVorzeichen = false}) => Row(
        children: [
          Expanded(child: _feld(von, 'von', mitVorzeichen)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('–')),
          Expanded(child: _feld(bis, 'bis', mitVorzeichen)),
        ],
      );

  Widget _feld(TextEditingController c, String hinweis, bool mitVorzeichen) => TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: true, signed: mitVorzeichen),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hinweis,
          suffixText: '€',
          filled: true,
          fillColor: kRow,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      );

  /// Vorschlaege fuellen die Felder nur vor - angewendet wird erst mit "Anwenden".
  Widget _vorschlag(String text, VoidCallback setzen) => ActionChip(
        label: Text(text, style: const TextStyle(fontSize: 11.5)),
        backgroundColor: kRow,
        side: BorderSide.none,
        onPressed: () {
          for (final c in [_aVon, _aBis, _pVon, _pBis]) {
            c.clear();
          }
          setzen();
          setState(() {});
        },
      );
}

/// Einstellungen des Preisalarms. Gibt die neuen Einstellungen zurueck, oder null bei Abbruch.
class PreisAlarmBlatt extends StatefulWidget {
  final PreisAlarmEinstellungen start;
  final Spiel spiel;

  const PreisAlarmBlatt({super.key, required this.start, this.spiel = Spiel.onePiece});

  @override
  State<PreisAlarmBlatt> createState() => _PreisAlarmBlattState();
}

class _PreisAlarmBlattState extends State<PreisAlarmBlatt> {
  late bool _an = widget.start.an;
  late bool _auchFallend = widget.start.auchFallend;
  late final _schwelle = TextEditingController(text: widget.start.schwelle.toStringAsFixed(2).replaceAll('.', ','));

  /// null = unbekannt, sonst ob Mitteilungen erscheinen duerfen.
  bool? _erlaubt;

  @override
  void initState() {
    super.initState();
    unawaited(_erlaubnisPruefen());
  }

  @override
  void dispose() {
    _schwelle.dispose();
    super.dispose();
  }

  Future<void> _erlaubnisPruefen() async {
    final ok = await PreisAlarmKanal.erlaubt();
    if (mounted) setState(() => _erlaubt = ok);
  }

  double? get _betrag {
    final v = euroLesen(_schwelle.text);
    if (v == null || v < PreisAlarmEinstellungen.kleinsteSchwelle) return null;
    return v;
  }

  Future<void> _einschalten(bool an) async {
    setState(() => _an = an);
    if (!an) return;
    if (await PreisAlarmKanal.erlaubt()) {
      if (mounted) setState(() => _erlaubt = true);
      return;
    }
    final ok = await PreisAlarmKanal.erlaubnisAnfragen();
    if (mounted) setState(() => _erlaubt = ok);
  }

  @override
  Widget build(BuildContext context) {
    final betrag = _betrag;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.spiel.istOnePiece ? 'Preisalarm' : 'Preisalarm für ${widget.spiel.kurz}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _an,
                activeThumbColor: kGold,
                onChanged: _einschalten,
                title: const Text('Mitteilung bei starker Preisänderung', style: TextStyle(fontSize: 14)),
                subtitle: const Text('Prüft alle 6 Stunden im Hintergrund die Karten deiner Sammlung.',
                    style: TextStyle(fontSize: 11.5, color: kDim)),
              ),
              const SizedBox(height: 6),
              const Text('Ab welcher Änderung je Karte?',
                  style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _schwelle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 15),
                      decoration: InputDecoration(
                        suffixText: '€',
                        filled: true,
                        fillColor: kRow,
                        isDense: true,
                        errorText: betrag == null ? 'mind. 0,05 €' : null,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final v in const [0.5, 1.0, 2.0, 5.0, 10.0])
                          ActionChip(
                            label: Text(formatEuro(v), style: const TextStyle(fontSize: 11.5)),
                            backgroundColor: kRow,
                            side: BorderSide.none,
                            onPressed: () => setState(() => _schwelle.text = v.toStringAsFixed(2).replaceAll('.', ',')),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                betrag == null
                    ? ''
                    : 'Beispiel: Eine Karte für 0,20 € meldet sich, sobald sie ${formatEuro(0.2 + betrag)} oder mehr kostet. '
                        'Verglichen wird mit dem Preis beim Einschalten bzw. bei der letzten Meldung der Karte – '
                        'ein Anstieg über mehrere Tage zählt also mit.',
                style: const TextStyle(fontSize: 11, color: kDim),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _auchFallend,
                activeThumbColor: kGold,
                onChanged: (v) => setState(() => _auchFallend = v),
                title: const Text('Auch melden, wenn Karten günstiger werden', style: TextStyle(fontSize: 14)),
              ),
              if (_an && _erlaubt == false)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0x33FF5252), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_off_outlined, size: 18, color: _rot),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Mitteilungen sind für die App blockiert. Geprüft wird trotzdem – '
                          'die Treffer stehen dann hier unter „Zuletzt gemeldet".',
                          style: TextStyle(fontSize: 11.5, height: 1.3),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await PreisAlarmKanal.einstellungenOeffnen();
                        },
                        child: const Text('Erlauben'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  final ok = await PreisAlarmKanal.probe(spiel: widget.spiel);
                  if (!mounted) return;
                  setState(() => _erlaubt = ok);
                  if (!ok && !_an) await _einschalten(true);
                },
                icon: const Icon(Icons.notifications_none, size: 18),
                label: const Text('Probemitteilung senden'),
              ),
              const Text(
                'Die Preise kommen einmal am Tag. Im Energiesparmodus kann Android die Prüfung verschieben – '
                'die Mitteilung kommt dann etwas später. Gemeldet wird je Karte die Änderung seit der letzten Prüfung.',
                style: TextStyle(fontSize: 10.5, color: kDim, height: 1.35),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: betrag == null
                          ? null
                          : () => Navigator.pop(
                                context,
                                PreisAlarmEinstellungen(an: _an, schwelle: betrag, auchFallend: _auchFallend),
                              ),
                      child: const Text('Speichern'),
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
