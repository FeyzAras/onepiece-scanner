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
import 'update_view.dart';
import 'widgets.dart';

/// Startseite: Welches Spiel? Dahinter liegt fuer jedes Spiel dieselbe App mit eigener
/// Sammlung, eigenen Ordnern, Decks und Preisen.
class SpielAuswahl extends StatefulWidget {
  const SpielAuswahl({super.key});

  @override
  State<SpielAuswahl> createState() => _SpielAuswahlState();
}

class _SpielAuswahlState extends State<SpielAuswahl> {
  static const _logoHell = Color(0xFFF4F1EA);
  static const _logoDunkel = Color(0xFF101218);

  final AppUpdate _update = AppUpdate();
  final AutoSicherung _sicherung = AutoSicherung();

  /// Diese Seite bleibt unter dem offenen Spiel bestehen und sichert deshalb fuer alle.
  late final AppLifecycleListener _lebenszyklus;

  Map<String, int> _karten = const {};
  Map<String, int> _meldungen = const {};

  /// Das gerade geoeffnete Spiel - fuer Mitteilungen, die bei laufender App angetippt werden.
  ({Spiel spiel, GlobalKey<HomePageState> seite})? _offen;

  @override
  void initState() {
    super.initState();
    unawaited(_zaehlen());
    unawaited(_update.vorbereiten());
    _lebenszyklus = AppLifecycleListener(onHide: () => unawaited(_sicherung.sichern()));
    unawaited(_sicherung.laden().then((_) => _sicherung.sichern(pruefen: true)));
    PreisAlarmKanal.horchen(_zielOeffnen);
    unawaited(PreisAlarmKanal.startZiel().then((ziel) {
      if (ziel != null && mounted) _zielOeffnen(ziel);
    }));
  }

  @override
  void dispose() {
    _lebenszyklus.dispose();
    _sicherung.dispose();
    _update.dispose();
    super.dispose();
  }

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
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 90),
              children: [
                const Text(appName, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text('Welches Spiel? Jedes hat seine eigene Sammlung.',
                    style: TextStyle(fontSize: 13.5, color: kDim)),
                const SizedBox(height: 18),
                for (final s in Spiel.alle) _kachel(s),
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
                      // Hier ist kein Spiel offen, alles ist gespeichert
                      onAnsehen: () => _update.zeigen(
                        context,
                        vorInstallation: () async {},
                        sicherungAnbieten: _sicherungTeilen,
                      ),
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

  /// Das Logo auf einer Platte. Fast alle Schriftzuege sind dunkel und brauchen hellen Grund.
  /// Den Namen liest der Screenreader aus dem Text daneben.
  Widget _logo(Spiel s) => Container(
        width: 118,
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: s.logoAufDunkel ? _logoDunkel : _logoHell,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Image.asset(
          s.logo,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => Icon(s.zeichen, color: s.farbe, size: 30),
        ),
      );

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
                _logo(s),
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
