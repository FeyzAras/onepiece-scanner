import 'dart:async';

import 'package:flutter/material.dart';

import 'app_update.dart';
import 'collection_export.dart';
import 'collection_store.dart';
import 'home_page.dart';
import 'preis_alarm.dart';
import 'sicherung.dart';
import 'sicherung_view.dart';
import 'spiel.dart';
import 'spiel_logo.dart';
import 'spiele_ordnung.dart';
import 'spiele_ordnung_view.dart';
import 'update_view.dart';
import 'widgets.dart';

/// Startseite: Welches Spiel? Dahinter liegt fuer jedes Spiel dieselbe App mit eigener
/// Sammlung, eigenen Ordnern, Decks und Preisen.
///
/// Reihenfolge und Auswahl der Spiele bestimmt der Nutzer ([SpieleOrdnung]). Ist nur noch eines
/// eingeblendet, oeffnet es sich beim Start von selbst.
class SpielAuswahl extends StatefulWidget {
  /// Nur fuer Tests. Sonst legt die Seite es selbst an.
  final AppUpdate? update;

  const SpielAuswahl({super.key, this.update});

  @override
  State<SpielAuswahl> createState() => _SpielAuswahlState();
}

class _SpielAuswahlState extends State<SpielAuswahl> {
  late final AppUpdate _update = widget.update ?? AppUpdate();
  final AutoSicherung _sicherung = AutoSicherung();

  /// Diese Seite bleibt unter dem offenen Spiel bestehen und sichert deshalb fuer alle.
  late final AppLifecycleListener _lebenszyklus;

  Map<String, int> _karten = const {};
  Map<String, int> _meldungen = const {};

  /// Null, bis sie gelesen ist. Bis dahin steht noch kein Spiel da - sonst spraengen die Kacheln.
  SpieleOrdnung? _ordnung;

  /// Das gerade geoeffnete Spiel - fuer Mitteilungen, die bei laufender App angetippt werden.
  ({Spiel spiel, GlobalKey<HomePageState> seite})? _offen;

  @override
  void initState() {
    super.initState();
    unawaited(_zaehlen());
    _update.addListener(_updateVonSelbst);
    unawaited(_update.vorbereiten());
    _lebenszyklus = AppLifecycleListener(
      onHide: () => unawaited(_sicherung.sichern()),
      onResume: () => unawaited(_update.nachsehen()),
    );
    unawaited(_sicherung.laden().then((_) => _sicherung.sichern(pruefen: true)));
    PreisAlarmKanal.horchen(_zielOeffnen);
    unawaited(_starten());
  }

  /// Liest die eigene Reihenfolge und oeffnet gegebenenfalls gleich ein Spiel: das einer
  /// angetippten Mitteilung, sonst das einzige eingeblendete.
  Future<void> _starten() async {
    final startZiel = PreisAlarmKanal.startZiel();
    final ordnung = await SpieleOrdnung.laden();
    if (!mounted) return;
    setState(() => _ordnung = ordnung);
    final ziel = await startZiel;
    if (!mounted) return;
    if (ziel != null && PreisAlarmKanal.spielZumZiel(ziel) != null) {
      _zielOeffnen(ziel);
      return;
    }
    final einziges = ordnung.einziges;
    // Nur, wenn der Nutzer nicht schneller war
    if (einziges != null && _offen == null && (ModalRoute.of(context)?.isCurrent ?? true)) {
      unawaited(_oeffnen(einziges));
    }
  }

  @override
  void dispose() {
    _lebenszyklus.dispose();
    _sicherung.dispose();
    _update.removeListener(_updateVonSelbst);
    if (widget.update == null) _update.dispose();
    super.dispose();
  }

  /// Nach dem Oeffnen der App: das Update-Blatt, wenn nichts anderes offen ist. Liegt schon ein
  /// Spiel darueber, uebernimmt es dessen Seite.
  void _updateVonSelbst() {
    if (!mounted || !_update.darfAufgehen || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    unawaited(_updateAnsehen());
  }

  // Hier ist kein Spiel offen, alles ist gespeichert
  Future<void> _updateAnsehen() =>
      _update.zeigen(context, vorInstallation: () async {}, sicherungAnbieten: _sicherungTeilen);

  Future<void> _zaehlen() async {
    final karten = await CollectionStore.kartenJeSpiel();
    if (mounted) setState(() => _karten = karten);
    final meldungen = <String, int>{};
    // Auch ohne eigene Karten: Zielpreise gelten fuer jede Karte
    for (final spiel in Spiel.alle) {
      final dateien = PreisAlarmDateien.fuer(spiel);
      final n = PreisAlarmDateien.neue(await dateien.meldungen(), await dateien.gesehen());
      if (n > 0) meldungen[spiel.id] = n;
    }
    if (mounted) setState(() => _meldungen = meldungen);
  }

  /// Eine Preisalarm-Mitteilung wurde angetippt: das Spiel oeffnen, zu dem sie gehoert.
  void _zielOeffnen(String ziel) {
    final spiel = PreisAlarmKanal.spielZumZiel(ziel);
    if (spiel == null) return;
    final offen = _offen;
    if (offen != null && offen.spiel == spiel) {
      offen.seite.currentState?.preisaenderungenOeffnen();
      return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    unawaited(_oeffnen(spiel, preise: true));
  }

  Future<void> _oeffnen(Spiel spiel, {bool preise = false}) async {
    final offen = (spiel: spiel, seite: GlobalKey<HomePageState>());
    _offen = offen;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          HomePage(key: offen.seite, spiel: spiel, update: _update, sicherung: _sicherung, preiseZeigen: preise),
    ));
    if (_offen == offen) _offen = null;
    unawaited(_sicherung.sichern());
    if (!mounted) return;
    // Ein Hinweis mit "Rückgängig" gehoert zu dem Spiel, das gerade geschlossen wird
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    await _zaehlen();
  }

  Future<void> _anpassen() => SpieleOrdnungSeite.oeffnen(
        context,
        ordnung: _ordnung ?? SpieleOrdnung.standard,
        karten: _karten,
        onAendern: (neu) {
          if (mounted) setState(() => _ordnung = neu);
          unawaited(neu.speichern());
        },
      );

  Future<void> _sicherungTeilen() async {
    try {
      await CollectionExport.sicherungenTeilen();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sicherung fehlgeschlagen: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordnung = _ordnung;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 90),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(appName, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    if (ordnung != null)
                      TextButton.icon(
                        onPressed: _anpassen,
                        icon: const Icon(Icons.tune, size: 18),
                        style: TextButton.styleFrom(
                          foregroundColor: kGold,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        label: const Text('Anpassen'),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('Welches Spiel? Jedes hat seine eigene Sammlung.',
                    style: TextStyle(fontSize: 13.5, color: kDim)),
                const SizedBox(height: 18),
                for (final s in ordnung?.sichtbar ?? const <Spiel>[]) _kachel(s),
                if (ordnung != null && ordnung.anzahlAusgeblendet > 0)
                  Center(
                    child: TextButton(
                      onPressed: _anpassen,
                      style: TextButton.styleFrom(foregroundColor: kDim),
                      child: Text(
                        ordnung.anzahlAusgeblendet == 1
                            ? '1 Spiel ausgeblendet'
                            : '${ordnung.anzahlAusgeblendet} Spiele ausgeblendet',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                SicherungsKachel(
                  sicherung: _sicherung,
                  onTap: () => SicherungSeite.oeffnen(
                    context,
                    sicherung: _sicherung,
                    onZurueckgeholt: (_) => _zaehlen(),
                  ),
                ),
                const SizedBox(height: 14),
                ListenableBuilder(
                  listenable: _update,
                  builder: (_, _) => Text(
                    _update.version.isEmpty ? '' : 'Version ${_update.version}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11.5, color: kDim),
                  ),
                ),
              ],
            ),
            ListenableBuilder(
              listenable: _update,
              builder: (_, _) => switch (_update.hinweis) {
                null => const SizedBox.shrink(),
                final info => Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: UpdateBanner(
                      info: info,
                      onAnsehen: () => unawaited(_updateAnsehen()),
                      onSchliessen: _update.hinweisAusblenden,
                    ),
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _kachel(Spiel s) {
    final karten = _karten[s.id] ?? 0, meldungen = _meldungen[s.id] ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: kSurface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: ValueKey('spiel-${s.id}'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => _oeffnen(s),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 13, 10, 13),
            child: Row(
              children: [
                SpielLogo(s),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.kurz, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(s.untertitel, style: const TextStyle(fontSize: 12, color: kDim, height: 1.3)),
                      if (karten > 0 || meldungen > 0) ...[
                        const SizedBox(height: 5),
                        Text(
                          [
                            if (karten > 0) kartenZahl(karten),
                            if (meldungen > 0) meldungen == 1 ? '1 neue Preismeldung' : '$meldungen neue Preismeldungen',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12, color: kGold, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: kDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
