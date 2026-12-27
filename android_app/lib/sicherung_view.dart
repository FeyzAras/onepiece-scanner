import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'collection_store.dart';
import 'sicherung.dart';
import 'spiel.dart';
import 'widgets.dart';

const _rot = Color(0xFFFF8A8A);

/// "heute, 18:30", "gestern, 09:05", sonst "24.12.2026, 18:30".
String zeitText(DateTime t, {DateTime? jetzt}) {
  String zwei(int n) => n.toString().padLeft(2, '0');
  final j = jetzt ?? DateTime.now();
  final uhr = '${zwei(t.hour)}:${zwei(t.minute)}';
  // Ueber UTC, sonst zaehlt der Tag der Zeitumstellung nicht als ganzer Tag
  final tage = DateTime.utc(j.year, j.month, j.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  return switch (tage) {
    0 => 'heute, $uhr',
    1 => 'gestern, $uhr',
    _ => '${zwei(t.day)}.${zwei(t.month)}.${t.year}, $uhr',
  };
}

/// Kachel auf der Startseite: ob gesichert wird und wann zuletzt.
class SicherungsKachel extends StatelessWidget {
  final AutoSicherung sicherung;
  final VoidCallback onTap;

  const SicherungsKachel({super.key, required this.sicherung, required this.onTap});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: sicherung,
        builder: (context, _) {
          final fehler = sicherung.fehler, zuletzt = sicherung.zuletzt;
          final (IconData zeichen, Color farbe, String text) = !sicherung.an
              ? (Icons.shield_outlined, kDim, 'Aus. Legt deine Sammlungen als Datei in einem Ordner deiner Wahl ab.')
              : fehler != null
                  ? (Icons.warning_amber, _rot, fehler)
                  : (Icons.verified_user_outlined, kOk, zuletzt == null ? 'An' : 'An · zuletzt ${zeitText(zuletzt)}');
          return Material(
            color: kSurface,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: const ValueKey('autosicherung'),
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
                child: Row(
                  children: [
                    Icon(zeichen, color: farbe, size: 24),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Automatische Sicherung',
                              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(text,
                              style: TextStyle(fontSize: 12, color: fehler != null ? _rot : kDim, height: 1.3)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: kDim),
                  ],
                ),
              ),
            ),
          );
        },
      );
}

/// Seite "Automatische Sicherung": Ordner waehlen, jetzt sichern, eine Sicherung zurueckholen.
class SicherungSeite extends StatefulWidget {
  final AutoSicherung sicherung;

  /// Nach dem Zurueckholen: Wer die Sammlung dieses Spiels gerade zeigt, muss sie neu lesen -
  /// sonst schriebe er beim naechsten Speichern den alten Stand zurueck.
  final Future<void> Function(Spiel spiel) onZurueckgeholt;

  const SicherungSeite({super.key, required this.sicherung, required this.onZurueckgeholt});

  static Future<void> oeffnen(
    BuildContext context, {
    required AutoSicherung sicherung,
    required Future<void> Function(Spiel spiel) onZurueckgeholt,
  }) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SicherungSeite(sicherung: sicherung, onZurueckgeholt: onZurueckgeholt),
      ));

  @override
  State<SicherungSeite> createState() => _SicherungSeiteState();
}

class _SicherungSeiteState extends State<SicherungSeite> {
  List<Sicherungsdatei>? _dateien;
  bool _listeFehlt = false;
  bool _beschaeftigt = false;
  final Set<String> _offen = {};

  AutoSicherung get s => widget.sicherung;

  @override
  void initState() {
    super.initState();
    unawaited(_listeLaden());
  }

  Future<void> _listeLaden() async {
    if (!s.an) {
      if (mounted) setState(() => _dateien = null);
      return;
    }
    try {
      final d = await s.dateien();
      if (mounted) {
        setState(() {
          _dateien = d;
          _listeFehlt = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _listeFehlt = true);
    }
  }

  void _melden(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Sperrt die Knoepfe, solange etwas laeuft, und liest danach die Liste neu.
  Future<void> _ausfuehren(Future<void> Function() arbeit) async {
    if (_beschaeftigt) return;
    setState(() => _beschaeftigt = true);
    try {
      await arbeit();
    } on PlatformException catch (e) {
      _melden(e.message ?? 'Das hat nicht geklappt.');
    } catch (e) {
      _melden('$e');
    }
    await _listeLaden();
    if (mounted) setState(() => _beschaeftigt = false);
  }

  Future<void> _ordnerWaehlen() => _ausfuehren(() async {
        if (await s.ordnerWaehlen() && s.fehler == null) _melden('Ordner gemerkt: ${s.ordnerName}');
      });

  Future<void> _jetztSichern() => _ausfuehren(() async {
        final n = await s.sichern(alle: true);
        if (s.fehler != null) return;
        _melden(n == 0 ? 'Es gibt noch nichts zu sichern.' : 'Gesichert: $n ${n == 1 ? 'Datei' : 'Dateien'}.');
      });

  Future<void> _ausschalten() => _ausfuehren(() async {
        await s.ausschalten();
        _melden('Automatische Sicherung aus. Die Dateien bleiben im Ordner.');
      });

  static String _inhalt(CollectionState z) => [
        kartenZahl(z.scans.length + z.unreadableScans.length),
        if (z.wishlist.isNotEmpty) '${z.wishlist.length} auf der Wunschliste',
        if (z.myDecks.isNotEmpty) '${z.myDecks.length} ${z.myDecks.length == 1 ? 'eigenes Deck' : 'eigene Decks'}',
        if (z.ziele.isNotEmpty) '${z.ziele.length} ${z.ziele.length == 1 ? 'Zielpreis' : 'Zielpreise'}',
      ].join(', ');

  Future<void> _zurueckholen(Sicherungsdatei d) => _ausfuehren(() async {
        final inhalt = await s.oeffnen(d);
        if (inhalt == null) {
          _melden('Diese Datei ist keine lesbare Sicherung. Es wurde nichts verändert.');
          return;
        }
        final jetzt = (await CollectionStore.kartenJeSpiel())[d.spiel.id] ?? 0;
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: kSurface,
            title: Text('${d.spiel.kurz} zurückholen?'),
            content: Text('Sicherung von ${zeitText(d.am)}: ${_inhalt(inhalt.stand)}.\n\n'
                '${jetzt == 0 ? 'Für ${d.spiel.kurz} liegt noch keine Karte in der App.' : 'Sie ersetzt deine jetzige Sammlung '
                    'mit ${kartenZahl(jetzt)}. Rückgängig geht das in der Sammlung von ${d.spiel.kurz} über das Symbol „Liste einlesen".'}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Zurückholen')),
            ],
          ),
        );
        if (ok != true) return;
        if (!await CollectionStore.importRaw(inhalt.roh, spiel: d.spiel)) {
          _melden('Die Sicherung ließ sich nicht einspielen. Es wurde nichts verändert.');
          return;
        }
        await widget.onZurueckgeholt(d.spiel);
        _melden('${d.spiel.kurz} zurückgeholt: ${_inhalt(inhalt.stand)}.');
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: kSurface,
          title: const Text('Automatische Sicherung', style: TextStyle(fontSize: 17)),
        ),
        body: ListenableBuilder(
          listenable: s,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
            children: [
              s.an ? _status() : _einschalten(),
              const SizedBox(height: 12),
              _hinweise(),
              if (s.an) ..._liste(),
            ],
          ),
        ),
      );

  Widget _kasten(List<Widget> inhalt) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: inhalt),
      );

  Widget _einschalten() => _kasten([
        const Text('Deine Sammlungen als Datei, ohne Konto',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text(
          'Wähle einen Ordner. Sobald du die App verlässt und sich etwas geändert hat, legt sie dort für jedes '
          'Spiel eine Datei ab: Karten, Ordner, Wunschliste, eigene Decks und Zielpreise.',
          style: TextStyle(fontSize: 13, color: Color(0xFFD7DBE0), height: 1.4),
        ),
        const SizedBox(height: 6),
        const Text(
          'Neues Handy oder App neu installiert? Wähle hier den Ordner mit deinen alten Sicherungen, dann kannst du '
          'sie zurückholen.',
          style: TextStyle(fontSize: 13, color: Color(0xFFD7DBE0), height: 1.4),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _beschaeftigt ? null : _ordnerWaehlen,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          icon: const Icon(Icons.folder_open, size: 18),
          label: const Text('Ordner auswählen'),
        ),
      ]);

  Widget _status() {
    final fehler = s.fehler, zuletzt = s.zuletzt;
    return _kasten([
      Row(
        children: [
          Icon(fehler == null ? Icons.verified_user_outlined : Icons.warning_amber,
              color: fehler == null ? kOk : _rot, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              fehler ?? (zuletzt == null ? 'An. Noch nichts zu sichern.' : 'Zuletzt gesichert: ${zeitText(zuletzt)}'),
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: fehler == null ? Colors.white : _rot),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text('Ordner: ${s.ordnerName}', style: const TextStyle(fontSize: 13, color: Color(0xFFD7DBE0))),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: _beschaeftigt ? null : _jetztSichern,
              // Nicht _beschaeftigt: Das gilt auch, waehrend nur die Rueckfrage offen ist
              child: s.laeuft
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Jetzt sichern'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _beschaeftigt ? null : _ordnerWaehlen,
              child: const Text('Anderer Ordner'),
            ),
          ),
        ],
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: _beschaeftigt ? null : _ausschalten,
          child: const Text('Ausschalten', style: TextStyle(fontSize: 12.5, color: kDim)),
        ),
      ),
    ]);
  }

  Widget _hinweise() => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Hinweis('Ein Ordner im Handyspeicher übersteht das Löschen der App, aber nicht den Verlust des Handys. '
                'Dagegen hilft eine SD-Karte oder ein Ordner, den eine Cloud-App abgleicht.'),
            _Hinweis('Aufgehoben wird je Spiel die neueste Datei der letzten 7 Tage mit Änderungen und eine pro Monat '
                'für 12 Monate. Andere Dateien im Ordner rührt die App nicht an.'),
            _Hinweis('Die oberste Ebene des Speichers und „Downloads" selbst lässt Android nicht zu. Nimm einen '
                'Unterordner oder lege im Auswahlfenster einen an.'),
          ],
        ),
      );

  // ------------------------------------------------------------------ Vorhandene Sicherungen

  List<Widget> _liste() {
    final dateien = _dateien;
    return [
      const SizedBox(height: 18),
      const Text('Sicherungen im Ordner', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      if (_listeFehlt)
        const Text('Der Ordner lässt sich gerade nicht lesen.', style: TextStyle(fontSize: 12.5, color: kDim))
      else if (dateien == null)
        const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
      else if (dateien.isEmpty)
        const Text('Noch keine.', style: TextStyle(fontSize: 12.5, color: kDim))
      else
        for (final spiel in Spiel.alle)
          if (dateien.where((d) => d.spiel == spiel).toList() case final eigene when eigene.isNotEmpty)
            _gruppe(spiel, eigene),
    ];
  }

  Widget _gruppe(Spiel spiel, List<Sicherungsdatei> dateien) {
    final offen = _offen.contains(spiel.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(spiel.zeichen, size: 16, color: spiel.farbe),
              const SizedBox(width: 8),
              Expanded(
                child: Text(spiel.kurz, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          for (final d in offen ? dateien : dateien.take(1))
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${zeitText(d.am)}${d.groesse == null ? '' : ' · ${(d.groesse! / 1024).ceil()} KB'}',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFFD7DBE0)),
                  ),
                ),
                TextButton(
                  onPressed: _beschaeftigt ? null : () => _zurueckholen(d),
                  child: const Text('Zurückholen', style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          if (dateien.length > 1)
            TextButton(
              onPressed: () => setState(() => offen ? _offen.remove(spiel.id) : _offen.add(spiel.id)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              child: Text(offen ? 'weniger' : '${dateien.length - 1} ältere anzeigen', style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _Hinweis extends StatelessWidget {
  final String text;

  const _Hinweis(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(text, style: const TextStyle(fontSize: 11.5, color: kDim, height: 1.35)),
      );
}
