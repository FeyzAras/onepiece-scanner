import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_installer.dart';
import 'update_service.dart';
import 'update_view.dart';

/// Eigene Version und angebotenes Update - einmal je App-Start, gemeinsam fuer die
/// Spielauswahl und alle Spiele.
///
/// Nach jedem Oeffnen der App wird nachgesehen. Gibt es ein Update, geht das Blatt dazu von selbst
/// auf ([darfAufgehen]) - aber nur gleich nach dem Oeffnen und hoechstens einmal je Start. Sonst
/// bleibt es beim schmalen Hinweis unten.
class AppUpdate extends ChangeNotifier {
  /// [frage] ersetzt die Abfrage beim Server. Nur fuer Tests.
  AppUpdate({Future<UpdateCheck> Function({required bool manuell, Duration? abstand})? frage}) : _eigeneFrage = frage;

  final Future<UpdateCheck> Function({required bool manuell, Duration? abstand})? _eigeneFrage;

  /// So lange nach dem Oeffnen darf das Blatt von selbst aufgehen. Danach ist man schon bei der
  /// Sache und wuerde unterbrochen.
  static const frist = Duration(seconds: 10);

  /// Kommt man aus dem Hintergrund zurueck, wird hoechstens einmal am Tag gefragt.
  static const abstandUnterwegs = Duration(hours: 24);

  String _version = '';
  UpdateInfo? _angebot;
  bool _hinweisAus = false;
  bool _gezeigt = false;
  Timer? _frist;
  bool _weg = false;

  /// Installierte Version, z.B. "0.18.0". Leer, solange unbekannt.
  String get version => _version;

  /// Das Update, auf das der Hinweis zeigt. Null, wenn es keins gibt oder er weggeklickt ist.
  UpdateInfo? get hinweis => _hinweisAus ? null : _angebot;

  /// Soll das Blatt jetzt von selbst aufgehen? Die offene Seite fragt das bei jeder Meldung und
  /// entscheidet, ob es dort gerade passt.
  bool get darfAufgehen => hinweis != null && !_gezeigt && (_frist?.isActive ?? false);

  @override
  void dispose() {
    _weg = true;
    _frist?.cancel();
    super.dispose();
  }

  void hinweisAusblenden() {
    if (_weg) return;
    _hinweisAus = true;
    notifyListeners();
  }

  /// Beim Start: eigene Version lesen, aufraeumen, still pruefen. Braucht Netz und blockiert
  /// deshalb nichts.
  Future<void> vorbereiten() async {
    _frist = Timer(frist, () {});
    try {
      _version = (await PackageInfo.fromPlatform()).version;
      if (_weg) return;
      notifyListeners();
    } catch (_) {
      // Ohne eigene Version keine Pruefung
      return;
    }
    // Reste frueherer Downloads entfernen - nach einer erfolgreichen Installation startet die
    // App neu und kann erst jetzt aufraeumen
    unawaited(updateOrdner().then(UpdateService.aufraeumen).catchError((_) {}));
    await _pruefen();
  }

  /// Bei der Rueckkehr in die App. Was dabei gefunden wird, zeigt nur der schmale Hinweis.
  Future<void> nachsehen() async {
    if (_version.isNotEmpty) await _pruefen(abstand: abstandUnterwegs);
  }

  Future<UpdateCheck> _pruefen({bool manuell = false, Duration? abstand}) async {
    final ergebnis = await (_eigeneFrage?.call(manuell: manuell, abstand: abstand) ??
        UpdateService.pruefen(
          installierteVersion: _version,
          androidVersion: await AppInstaller.androidVersion(),
          manuell: manuell,
          abstand: abstand,
        ));
    // Ohne Antwort gilt weiter, was schon bekannt ist
    if (_weg || ergebnis.gedrosselt || (ergebnis.fehler != null && !manuell)) return ergebnis;
    _angebot = ergebnis.angebot;
    if (manuell) _hinweisAus = false;
    notifyListeners();
    return ergebnis;
  }

  /// "Nach Updates suchen" aus dem Menue. Sagt immer, was herauskam.
  Future<void> suchen(
    BuildContext context, {
    required void Function(String text) melden,
    required Future<void> Function() vorInstallation,
    required Future<void> Function() sicherungAnbieten,
  }) async {
    if (_version.isEmpty) return melden('Die eigene Version ist unbekannt — Prüfung nicht möglich.');
    final ergebnis = await _pruefen(manuell: true);
    if (!context.mounted) return;
    if (ergebnis.angebot != null) {
      await zeigen(context, vorInstallation: vorInstallation, sicherungAnbieten: sicherungAnbieten);
    } else {
      melden(ergebnis.fehler ?? 'Du hast die neueste Version ($_version).');
    }
  }

  Future<void> zeigen(
    BuildContext context, {
    required Future<void> Function() vorInstallation,
    required Future<void> Function() sicherungAnbieten,
  }) async {
    final info = _angebot;
    if (info == null) return;
    _gezeigt = true;
    await showUpdateSheet(
      context,
      info: info,
      installierteVersion: _version,
      vorInstallation: vorInstallation,
      sicherungAnbieten: sicherungAnbieten,
    );
    // Gesehen und weggelegt - bis zum naechsten Oeffnen der App reicht das
    hinweisAusblenden();
  }
}
