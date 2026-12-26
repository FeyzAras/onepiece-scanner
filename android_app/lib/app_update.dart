import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_installer.dart';
import 'update_service.dart';
import 'update_view.dart';

/// Eigene Version und angebotenes Update - einmal je App-Start, gemeinsam fuer die
/// Spielauswahl und alle Spiele.
class AppUpdate extends ChangeNotifier {
  String _version = '';
  UpdateInfo? _angebot;
  bool _hinweisAus = false;

  /// Installierte Version, z.B. "0.18.0". Leer, solange unbekannt.
  String get version => _version;

  /// Das Update, auf das der Hinweis zeigt. Null, wenn es keins gibt oder er weggeklickt ist.
  UpdateInfo? get hinweis => _hinweisAus ? null : _angebot;

  void hinweisAusblenden() {
    _hinweisAus = true;
    notifyListeners();
  }

  /// Beim Start: eigene Version lesen, aufraeumen, still pruefen. Braucht Netz und blockiert
  /// deshalb nichts.
  Future<void> vorbereiten() async {
    try {
      _version = (await PackageInfo.fromPlatform()).version;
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

  Future<UpdateCheck> _pruefen({bool manuell = false}) async {
    final ergebnis = await UpdateService.pruefen(
      installierteVersion: _version,
      androidVersion: await AppInstaller.androidVersion(),
      manuell: manuell,
    );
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
    await showUpdateSheet(
      context,
      info: info,
      installierteVersion: _version,
      vorInstallation: vorInstallation,
      sicherungAnbieten: sicherungAnbieten,
    );
  }
}
