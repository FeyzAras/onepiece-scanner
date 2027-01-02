import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'ausgaben_wahl.dart';
import 'auswahl_teile.dart';
import 'card_model.dart';
import 'deck_auswahl.dart';
import 'deck_details.dart';
import 'druck_karte.dart';
import 'line_chart.dart';
import 'my_decks.dart';
import 'my_decks_view.dart' show KostenKurve;
import 'spiel.dart';
import 'spiel_deck_teile.dart';
import 'spiel_decks.dart';
import 'spiel_meta_ordnung.dart';
import 'spielprotokoll_view.dart';
import 'widgets.dart';

/// "Commander" bei Magic, "Leader" bei Fusion World.
String anfuehrerWort(Spiel spiel) => spiel.id == 'mtg' ? 'Commander' : 'Leader';

/// Spielprotokoll eines Decks. Vorgeschlagen werden als Gegner die Decks aus der Rangliste des
/// Formats, bei Fusion World die Leader, bei Commander-Decks alle Commander.
ProtokollUmgebung protokollVon(SpielDeckUmgebung u, String deckId) {
  final format = DeckFormat.finde(u.spiel, u.decks.deck(deckId)?.format);
  return ProtokollUmgebung(
    decks: u.decks,
    deckId: deckId,
    mehrere: format.id == 'commander',
    beispiel: switch (u.spiel.id) {
      'mtg' when format.anfuehrer => 'z. B. Krenko, Mob Boss',
      'pkm' => 'z. B. Dragapult',
      'lor' => 'z. B. Amethyst/Stahl',
      'fw' => 'z. B. Son Goku',
      _ => 'z. B. Mono Rot Aggro',
    },
    suche: (text) sync* {
      final woerter = falte(text).split(' ').where((w) => w.isNotEmpty).toList();
      bool passt(String name) => woerter.every(falte(name).contains);
      if (u.spiel.id == 'fw' && woerter.isNotEmpty) {
        for (final k in u.katalog.spielkarten) {
          final name = '${k.name} (${k.nummer})';
          if (SpielRegeln.darfAnfuehren(k, u.spiel) && passt(name)) yield name;
        }
      }
      final tabellen = u.meta?.tabellen ?? const [];
      final zumFormat = tabellen.where((t) => t.formatName == format.name).toList();
      for (final t in zumFormat.isEmpty ? tabellen : zumFormat) {
        for (final z in t.zeilen) {
          if (passt(z.name)) yield z.name;
        }
      }
      if (u.spiel.id == 'mtg' && format.anfuehrer && woerter.isNotEmpty) {
        yield* u.katalog
            .suchen(text, max: 6, nur: (k) => SpielRegeln.darfAnfuehren(k, u.spiel))
            .map((k) => k.name);
      }
    },
  );
}

ListenAbgleich _alsListe(MeinDeck d, SpielKatalog katalog) => ListenAbgleich.von(
      katalog,
      karten: [for (final e in d.karten.entries) (anzahl: e.value, karte: e.key)],
      kommandeure: [?d.leaderId, ?d.partnerId],
    );

/// Liste der eigenen Decks eines Spiels.
class SpielDeckListe extends StatelessWidget {
  final SpielDeckUmgebung umgebung;

  const SpielDeckListe({super.key, required this.umgebung});

  SpielDeckUmgebung get u => umgebung;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: u.decks,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _neuesDeck(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Neues Deck'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _einfuegen(context),
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: const Text('Liste einfügen'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (u.decks.decks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24, horizontal: 8),
                child: Text(
                  'Noch keine eigenen Decks.\n\n'
                  '„Liste einfügen" übernimmt eine Deckliste aus der Zwischenablage, so wie die meisten Seiten '
                  'sie kopieren.\n\n'
                  'Oder als Vorlage: ein Deck aus der Meta antippen → „Als eigenes Deck übernehmen".',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kDim, height: 1.5, fontSize: 13),
                ),
              ),
            for (final d in u.decks.decks) _kachel(context, d),
          ],
        ),
      );

  Widget _kachel(BuildContext context, MeinDeck d) {
    final p = SpielRegeln.pruefen(d, u.katalog);
    final liste = _alsListe(d, u.katalog);
    return SpielDeckKachel(
      umgebung: u,
      bild: p.anfuehrer.firstOrNull ?? deckBild(u.katalog, d.name, liste),
      titel: d.name,
      unten: '${p.format.name} · '
          '${p.gueltig ? 'spielbereit' : '${p.anzahl}/${p.format.groesse} · ${hinweise(p.meldungen.length)}'}',
      bilanz: protokollKurz(d),
      liste: liste,
      hinten: Icon(p.gueltig ? Icons.check_circle : Icons.info_outline, size: 18, color: p.gueltig ? kChartGut : kGold),
      onTap: () => SpielDeckEditor.oeffnen(context, u, d.id),
    );
  }

  Future<void> _neuesDeck(BuildContext context) async {
    final format = await formatWaehlen(context, u.spiel);
    if (format == null || !context.mounted) return;
    DruckKarte? anfuehrer;
    if (format.anfuehrer) {
      anfuehrer = await AnfuehrerWahl.waehlen(context, u, format);
      if (anfuehrer == null || !context.mounted) return;
    }
    final id = u.decks.anlegen(
      name: anfuehrer == null ? '${format.name}-Deck' : '${anfuehrer.name}-Deck',
      leaderId: anfuehrer?.id,
      format: format.id,
    );
    SpielDeckEditor.oeffnen(context, u, id);
  }

  Future<void> _einfuegen(BuildContext context) async {
    final text = await _textDialog(context);
    if (text == null || text.trim().isEmpty || !context.mounted) return;
    final r = SpielDeckText.lesen(text, u.katalog);
    if (r.karten.isEmpty && r.kommandeure.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('In dem Text steht keine Karte, die der Katalog kennt.')));
      return;
    }
    final v = deckAusText(r.karten, r.kommandeure, u.katalog);
    final anfuehrer = v.leaderId == null ? null : u.katalog.karte(v.leaderId!);
    final id = u.decks.anlegen(
      name: anfuehrer == null ? 'Eingefügtes Deck' : '${anfuehrer.name}-Deck',
      leaderId: v.leaderId,
      partnerId: v.partnerId,
      format: v.format,
      karten: v.karten,
    );
    if (r.nichtErkannt.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${r.nichtErkannt.length} Zeile(n) nicht erkannt: ${r.nichtErkannt.take(3).join(', ')}'),
        duration: const Duration(seconds: 6),
      ));
    }
    SpielDeckEditor.oeffnen(context, u, id);
  }

  Future<String?> _textDialog(BuildContext context) {
    final feld = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Deckliste einfügen'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: feld,
                minLines: 6,
                maxLines: 10,
                style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: u.spiel.importBeispiel,
                  filled: true,
                  fillColor: kRow,
                  border: const OutlineInputBorder(borderSide: BorderSide.none),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final daten = await Clipboard.getData(Clipboard.kTextPlain);
                    feld.text = daten?.text ?? '';
                  },
                  icon: const Icon(Icons.content_paste, size: 16),
                  label: const Text('Aus Zwischenablage'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, feld.text), child: const Text('Übernehmen')),
        ],
      ),
    );
  }
}

/// Aus einer eingelesenen Liste ein Deck machen: Commander und Format erkennen.
///
/// Viele Seiten kopieren Commander-Decks ohne Ueberschrift. Hundert verschiedene Karten sind
/// trotzdem eindeutig eins; steht der Commander als erste Karte da, wird er uebernommen.
({String? leaderId, String? partnerId, String format, Map<String, int> karten}) deckAusText(
  Map<String, int> karten,
  List<String> kommandeure,
  SpielKatalog katalog,
) {
  final spiel = katalog.spiel;
  final rest = {...karten};
  final anfuehrer = [...kommandeure];
  final formate = DeckFormat.von(spiel);
  final summe = rest.values.fold(0, (s, n) => s + n);
  if (spiel.id == 'mtg' && anfuehrer.isEmpty && summe >= 99) {
    final einzeln = rest.entries.every((e) => e.value == 1 || (katalog.karte(e.key)?.karte.hoechstens ?? 0) > 4);
    final erste = rest.isEmpty ? null : katalog.karte(rest.keys.first);
    if (einzeln && erste != null && SpielRegeln.darfAnfuehren(erste.karte, spiel)) {
      anfuehrer.add(erste.id);
      rest.remove(erste.id);
    }
  }
  final passende = formate.where((f) => f.anfuehrer == anfuehrer.isNotEmpty || formate.length == 1).toList();
  bool erlaubt(DeckFormat f) =>
      f.bit == null ||
      [...rest.keys, ...anfuehrer].every((id) => (katalog.karte(id)?.karte.formate ?? 0) & (1 << f.bit!) != 0);
  final format = passende.where(erlaubt).firstOrNull ?? passende.firstOrNull ?? formate.first;
  return (
    leaderId: anfuehrer.firstOrNull,
    partnerId: anfuehrer.length > 1 ? anfuehrer[1] : null,
    format: format.id,
    karten: rest,
  );
}

/// Welches Format? Gibt es nur eins, wird nicht gefragt.
Future<DeckFormat?> formatWaehlen(BuildContext context, Spiel spiel, {String? jetzt}) async {
  final alle = DeckFormat.von(spiel);
  if (alle.length == 1) return alle.single;
  return zeigeWahlBlatt<DeckFormat>(
    context,
    'Für welches Format?',
    (ctx) => [
      for (final f in alle)
        WahlZeile(
          titel: f.name,
          unten: f.anfuehrer
              ? '${f.groesse} Karten mit ${anfuehrerWort(spiel)}, jede nur einmal'
              : '${f.genau ? 'genau' : 'mindestens'} ${f.groesse} Karten, bis zu ${f.kopien} gleiche',
          gewaehlt: f.id == jetzt,
          onTap: () => Navigator.pop(ctx, f),
        ),
    ],
  );
}

/// Ein Deck bearbeiten: Format, Commander, Karten, laufende Regelpruefung, Sammlung.
class SpielDeckEditor extends StatefulWidget {
  final SpielDeckUmgebung umgebung;
  final String deckId;

  const SpielDeckEditor({super.key, required this.umgebung, required this.deckId});

  static void oeffnen(BuildContext context, SpielDeckUmgebung umgebung, String deckId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SpielDeckEditor(umgebung: umgebung, deckId: deckId),
      ));

  @override
  State<SpielDeckEditor> createState() => _SpielDeckEditorState();
}

class _SpielDeckEditorState extends State<SpielDeckEditor> with DeckAuswahl {
  SpielDeckUmgebung get u => widget.umgebung;
  Spiel get spiel => u.spiel;

  @override
  String get deckId => widget.deckId;
  @override
  MeineDecks get decks => u.decks;
  @override
  DruckKarte? karteVon(String id) => u.katalog.karte(id);

  @override
  bool passtIn(MeinDeck ziel, String id) {
    final k = u.katalog.karte(id);
    return k == null || SpielRegeln.passt(k.karte, ziel, u.katalog);
  }

  @override
  String deckStand(MeinDeck deck) {
    final p = SpielRegeln.pruefen(deck, u.katalog);
    return '${p.format.name} · ${p.anzahl}/${p.format.groesse} Karten';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: u.decks,
        builder: (context, _) {
          final deck = u.decks.deck(deckId);
          if (deck == null) return const Scaffold(backgroundColor: kBg, body: Center(child: Text('Deck gelöscht.')));
          final p = SpielRegeln.pruefen(deck, u.katalog);
          final liste = _alsListe(deck, u.katalog);
          return mitAuswahl(Scaffold(
            backgroundColor: kBg,
            bottomNavigationBar: waehltAus ? auswahlFuss(deck) : null,
            appBar: waehltAus ? auswahlKopf(deck) : AppBar(
              backgroundColor: kSurface,
              title: GestureDetector(
                onTap: () => _umbenennen(context, deck),
                child: Text(deck.name, style: const TextStyle(fontSize: 17)),
              ),
              actions: [
                IconButton(
                  tooltip: 'Als Deckliste teilen',
                  icon: const Icon(Icons.ios_share),
                  onPressed: () => SharePlus.instance
                      .share(ShareParams(text: SpielDeckText.schreiben(deck, u.katalog), subject: deck.name)),
                ),
                PopupMenuButton<String>(
                  color: kRow,
                  onSelected: (w) => switch (w) {
                    'name' => _umbenennen(context, deck),
                    'kopie' => duplizieren((id) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                        builder: (_) => SpielDeckEditor(umgebung: u, deckId: id)))),
                    _ => _loeschen(context, deck),
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'name', child: Text('Umbenennen')),
                    PopupMenuItem(value: 'kopie', child: Text('Deck duplizieren')),
                    PopupMenuItem(value: 'loeschen', child: Text('Deck löschen')),
                  ],
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
              children: [
                if (p.format.anfuehrer) ...[_anfuehrer(context, deck, p), const SizedBox(height: 12)],
                _status(context, deck, p),
                const SizedBox(height: 12),
                ProtokollKasten(umgebung: protokollVon(u, deckId)),
                const SizedBox(height: 12),
                _statistik(liste),
                const SizedBox(height: 12),
                _sammlung(liste),
                const SizedBox(height: 16),
                Text('Karten (${deck.anzahl})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (!waehltAus)
                  kartenKnoepfe(deck, onHinzufuegen: () => SpielDeckSuche.oeffnen(context, u, deckId)),
                const SizedBox(height: 6),
                if (deck.karten.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text('Noch leer — „Karten hinzufügen" zeigt nur, was in dieses Deck darf.',
                        style: TextStyle(color: kDim, fontSize: 12.5)),
                  ),
                for (final MapEntry(key: art, value: karten) in nachArt(spiel, liste.karten).entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 4),
                    child: Text('${spiel.typName(art)} (${karten.fold(0, (s, e) => s + e.anzahl)})',
                        style: const TextStyle(fontSize: 12, color: kDim, fontWeight: FontWeight.w600)),
                  ),
                  for (final e in karten) _kartenZeile(context, deck, p, e.karte, e.anzahl),
                ],
                for (final e in liste.unbekannt) _unbekannteZeile(e.karte, e.anzahl),
              ],
            ),
          ));
        },
      );

  Widget _kasten({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(14)),
        child: child,
      );

  Widget _anfuehrer(BuildContext context, MeinDeck deck, SpielPruefung p) {
    final wort = anfuehrerWort(spiel);
    final erster = deck.leaderId == null ? null : u.katalog.karte(deck.leaderId!);
    final zweiter = deck.partnerId == null ? null : u.katalog.karte(deck.partnerId!);
    final partner = spiel.id == 'mtg' && erster != null && (zweiter != null || erster.karte.hat(Merkmal.partner));

    Widget zeile(DruckKarte? k, String titel, {required VoidCallback onWahl, VoidCallback? onWeg}) => Row(
          children: [
            GestureDetector(
              onTap: k == null ? null : () => FullScreenCard.show(context, k),
              child: leaderBild(k, 46),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titel, style: const TextStyle(fontSize: 11, color: kDim)),
                  Text(k?.name ?? 'Noch keiner gewählt',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                  if (k != null) ...[
                    const SizedBox(height: 4),
                    SpielFarbPunkte(spiel, spiel.id == 'mtg' ? k.karte.identitaet : k.karte.farben),
                  ],
                ],
              ),
            ),
            if (onWeg != null)
              IconButton(
                tooltip: 'Entfernen',
                onPressed: onWeg,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18, color: kDim),
              ),
            TextButton(onPressed: onWahl, child: Text(k == null ? 'Wählen' : 'Ändern')),
          ],
        );

    return _kasten(
      child: Column(
        children: [
          zeile(erster, wort, onWahl: () async {
            final neu = await AnfuehrerWahl.waehlen(context, u, p.format);
            final jetzt = u.decks.deck(deckId);
            if (neu != null && jetzt != null) u.decks.ersetzen(jetzt.kopieMit(leaderId: neu.id));
          }),
          if (partner) ...[
            const Divider(height: 18, color: kChip),
            zeile(
              zweiter,
              'Zweiter Commander (Partner oder Hintergrund)',
              onWahl: () async {
                final neu = await AnfuehrerWahl.waehlen(context, u, p.format, zu: erster);
                final jetzt = u.decks.deck(deckId);
                if (neu != null && jetzt != null) u.decks.ersetzen(jetzt.kopieMit(partnerId: neu.id));
              },
              onWeg: zweiter == null ? null : () => u.decks.ersetzen(deck.kopieMit(ohnePartner: true)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _status(BuildContext context, MeinDeck deck, SpielPruefung p) => _kasten(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${p.anzahl}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                Expanded(
                  child: Text(' / ${p.format.groesse} Karten',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, color: kDim)),
                ),
                if (DeckFormat.von(spiel).length > 1)
                  ActionChip(
                    label: Text(p.format.name, style: const TextStyle(fontSize: 12)),
                    avatar: const Icon(Icons.expand_more, size: 16, color: kDim),
                    backgroundColor: kRow,
                    side: BorderSide.none,
                    tooltip: 'Format wechseln',
                    onPressed: () async {
                      final neu = await formatWaehlen(context, spiel, jetzt: p.format.id);
                      final jetzt = u.decks.deck(deckId);
                      if (neu != null && jetzt != null) u.decks.ersetzen(jetzt.kopieMit(format: neu.id));
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            FortschrittsBalken(anteil: p.anzahl / p.format.groesse, komplett: p.gueltig),
            const SizedBox(height: 10),
            if (p.gueltig)
              const Row(
                children: [
                  Icon(Icons.check_circle, color: kChartGut, size: 18),
                  SizedBox(width: 6),
                  Text('spielbereit', style: TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            for (final m in [...p.meldungen, ...p.hinweise])
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, size: 15, color: kGold),
                    const SizedBox(width: 6),
                    Expanded(child: Text(m, style: const TextStyle(fontSize: 12.5, height: 1.35))),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(DeckFormat.regelText(spiel, p.format),
                style: const TextStyle(fontSize: 10.5, color: kDim, height: 1.35)),
          ],
        ),
      );

  Widget _statistik(ListenAbgleich liste) {
    final arten = nachArt(spiel, liste.karten);
    // Bei Pokémon stehen im Kostenfeld die KP - daraus wird keine Kurve
    final kurve = List.filled(11, 0);
    if (spiel.id != 'pkm') {
      for (final e in liste.karten) {
        if (e.karte.karte.art != 'LAND') kurve[e.karte.karte.kosten.clamp(0, 10)] += e.anzahl;
      }
    }
    return _kasten(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (kurve.any((n) => n > 0)) ...[
            Text(spiel.id == 'mtg' ? 'Manakurve (ohne Länder)' : 'Kostenkurve',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            KostenKurve(werte: kurve),
            const SizedBox(height: 10),
          ],
          Text(
            arten.isEmpty
                ? 'Noch keine Karten.'
                : [
                    for (final e in arten.entries) '${e.value.fold(0, (s, k) => s + k.anzahl)}× ${spiel.typName(e.key)}',
                  ].join(' · '),
            style: const TextStyle(fontSize: 12, color: kDim, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _sammlung(ListenAbgleich liste) {
    final b = liste.besitz(u.besitz);
    final fehlend = b.fehlend.values.fold(0, (s, n) => s + n);
    final wert = u.wert(liste), fehlWert = u.fehlWert(b.fehlend);
    return _kasten(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${b.hat} von ${b.braucht} Karten in deiner Sammlung',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          FortschrittsBalken(
            anteil: b.braucht == 0 ? 0 : b.hat / b.braucht,
            komplett: b.braucht > 0 && b.hat >= b.braucht,
          ),
          const SizedBox(height: 5),
          Text(
            [
              if (wert > 0) 'Wert des Decks ${formatEuro(wert)}',
              if (fehlWert > 0) 'fehlende Karten ab ${formatEuro(fehlWert)}',
              'jede Ausgabe zählt',
            ].join(' · '),
            style: const TextStyle(fontSize: 11, color: kDim, height: 1.35),
          ),
          if (fehlend > 0) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => u.aufWunschliste(b.fehlend),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                icon: const Icon(Icons.star_border, size: 18),
                label: Text('$fehlend fehlende Karten auf die Wunschliste'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kartenZeile(BuildContext context, MeinDeck deck, SpielPruefung p, DruckKarte k, int anzahl) {
    final hinweis = p.jeKarte[k.id];
    final voll = SpielRegeln.imDeck(deck, k.karte, u.katalog) >= SpielRegeln.grenze(k.karte, spiel, p.format);
    return markierbar(k.id, Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          GestureDetector(onTap: () => FullScreenCard.show(context, k), child: CardImage(card: k, width: 34)),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: spiel.vieleAusgaben && k.karte.drucke.length > 1 ? () => _ausgabeWechseln(context, k) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(k.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                  Text(hinweis ?? k.kurzzeile,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: hinweis != null ? kAccent : kDim)),
                ],
              ),
            ),
          ),
          if (waehltAus)
            auswahlHaken(k.id, anzahl)
          else ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: anzahl == 1 ? 'Aus dem Deck nehmen' : 'Eine weniger',
              onPressed: () => u.decks.setzeKarte(deckId, k.id, anzahl - 1),
              icon: Icon(anzahl == 1 ? Icons.delete_outline : Icons.remove, size: 18, color: kDim),
            ),
            SizedBox(
              width: 20,
              child: Text('$anzahl', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Eine mehr',
              onPressed: voll ? null : () => u.decks.setzeKarte(deckId, k.id, anzahl + 1),
              icon: const Icon(Icons.add, size: 18),
            ),
          ],
        ],
      ),
    ));
  }

  Widget _unbekannteZeile(String id, int anzahl) => markierbar(id, Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text('$anzahl× $id – unbekannte Karte', style: const TextStyle(fontSize: 12.5, color: kAccent)),
            ),
            if (waehltAus)
              auswahlHaken(id, anzahl)
            else
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Aus dem Deck nehmen',
                onPressed: () => u.decks.setzeKarte(deckId, id, 0),
                icon: const Icon(Icons.delete_outline, size: 18, color: kDim),
              ),
          ],
        ),
      ));

  Future<void> _ausgabeWechseln(BuildContext context, DruckKarte k) async {
    final neu = await AusgabenWahl.zeigen(
      context,
      karte: k,
      preisVon: u.preisVon,
      besitzVon: (x) => 0,
      foilVon: u.katalog.foilVon,
      titel: 'Welche Ausgabe ins Deck?',
    );
    final deck = u.decks.deck(deckId);
    if (neu == null || neu.id == k.id || deck == null) return;
    final karten = {...deck.karten};
    final n = karten.remove(k.id);
    if (n == null) return;
    karten[neu.id] = (karten[neu.id] ?? 0) + n;
    u.decks.ersetzen(deck.kopieMit(karten: karten));
  }

  Future<void> _umbenennen(BuildContext context, MeinDeck deck) async {
    final name = await deckNameFragen(context, titel: 'Deck umbenennen', vorschlag: deck.name);
    final jetzt = u.decks.deck(deck.id);
    if (name != null && jetzt != null) u.decks.ersetzen(jetzt.kopieMit(name: name));
  }

  Future<void> _loeschen(BuildContext context, MeinDeck deck) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: Text('„${deck.name}" löschen?'),
        content: Text('Die Karten deiner Sammlung bleiben unberührt — nur die Deckliste geht weg.${protokollGehtMit(deck)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      Navigator.of(context).pop();
      u.decks.loeschen(deck.id);
    }
  }
}

/// Eine Karte in einer Suchliste.
class _SuchZeile extends StatelessWidget {
  final DruckKarte karte;
  final String unten;
  final Widget? hinten;
  final VoidCallback? onTap;

  const _SuchZeile({required this.karte, required this.unten, this.hinten, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              GestureDetector(
                onTap: onTap ?? () => FullScreenCard.show(context, karte),
                child: CardImage(card: karte, width: 36),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(karte.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text(unten,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10.5, color: kDim)),
                  ],
                ),
              ),
              ?hinten,
            ],
          ),
        ),
      );
}

/// Karten zum Deck hinzufuegen - nur, was hineindarf.
class SpielDeckSuche extends StatefulWidget {
  final SpielDeckUmgebung umgebung;
  final String deckId;

  const SpielDeckSuche({super.key, required this.umgebung, required this.deckId});

  static void oeffnen(BuildContext context, SpielDeckUmgebung umgebung, String deckId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SpielDeckSuche(umgebung: umgebung, deckId: deckId),
      ));

  @override
  State<SpielDeckSuche> createState() => _SpielDeckSucheState();
}

class _SpielDeckSucheState extends State<SpielDeckSuche> {
  final TextEditingController _suche = TextEditingController();
  bool _nurBesitz = false;

  Object? _fuer;
  List<DruckKarte> _treffer = const [];

  SpielDeckUmgebung get u => widget.umgebung;

  @override
  void dispose() {
    _suche.dispose();
    super.dispose();
  }

  List<DruckKarte> _suchen(MeinDeck deck) {
    // Mengen im Deck aendern das Ergebnis nicht - nur Anfuehrer, Format und die Anfrage
    final fuer = (_suche.text.trim(), _nurBesitz, deck.leaderId, deck.partnerId, deck.format);
    if (fuer == _fuer) return _treffer;
    _fuer = fuer;
    bool passt(SpielKarte k) =>
        (!_nurBesitz || u.besitz(k.drucke.first) > 0) && SpielRegeln.passt(k, deck, u.katalog);
    if (_suche.text.trim().isNotEmpty) return _treffer = u.katalog.suchen(_suche.text, nur: passt);
    if (!_nurBesitz) return _treffer = const [];
    // Ohne Suchwort: was in der Sammlung liegt und passt
    return _treffer = [
      for (final k in u.katalog.spielkarten)
        if (passt(k)) SpielKatalog.vorzeigedruck(k),
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: u.decks,
        builder: (context, _) {
          final deck = u.decks.deck(widget.deckId);
          if (deck == null) return const Scaffold(backgroundColor: kBg);
          final format = DeckFormat.finde(u.spiel, deck.format);
          final treffer = _suchen(deck);
          return Scaffold(
            backgroundColor: kBg,
            appBar: AppBar(
              backgroundColor: kSurface,
              title: Text('Karten · ${SpielRegeln.pruefen(deck, u.katalog).anzahl}/${format.groesse}',
                  style: const TextStyle(fontSize: 16)),
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: SuchFeld(
                    controller: _suche,
                    hinweis: 'Name, deutsch oder englisch …',
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      FilterWahl('Nur meine Karten', an: _nurBesitz, onTap: () => setState(() => _nurBesitz = !_nurBesitz)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('Nur was in ${format.name} und zu diesem Deck passt',
                            style: const TextStyle(fontSize: 11, color: kDim)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: treffer.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(
                            _suche.text.trim().isEmpty
                                ? (_nurBesitz ? 'In deiner Sammlung passt keine Karte in dieses Deck.' : 'Gib einen Kartennamen ein.')
                                : 'Nichts gefunden, was in dieses Deck darf.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: kDim),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          itemCount: treffer.length,
                          itemBuilder: (context, i) => _zeile(deck, format, treffer[i]),
                        ),
                ),
              ],
            ),
          );
        },
      );

  Widget _zeile(MeinDeck deck, DeckFormat format, DruckKarte k) {
    final imDeck = SpielRegeln.imDeck(deck, k.karte, u.katalog);
    final voll = imDeck >= SpielRegeln.grenze(k.karte, u.spiel, format);
    final hat = u.besitz(k);
    return _SuchZeile(
      karte: k,
      unten: [k.nameDe ?? k.typText, if (hat > 0) '×$hat im Besitz'].join(' · '),
      hinten: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (imDeck > 0) Text('$imDeck', style: const TextStyle(fontWeight: FontWeight.w700, color: kGold)),
          IconButton(
            tooltip: voll ? 'Mehr sind nicht erlaubt' : 'Hinzufügen',
            onPressed: voll ? null : () => _hinzufuegen(deck, k),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }

  /// Steht schon eine Ausgabe dieser Karte im Deck, kommt sie dazu statt einer zweiten.
  void _hinzufuegen(MeinDeck deck, DruckKarte k) {
    final schon = deck.karten.keys.where((id) => u.katalog.karte(id)?.gruppe == k.gruppe).firstOrNull;
    final id = schon ?? (u.spiel.vieleAusgaben ? SpielKatalog.vorzeigedruck(k.karte).id : k.id);
    u.decks.setzeKarte(widget.deckId, id, (deck.karten[id] ?? 0) + 1);
  }
}

/// Commander oder Leader auswaehlen.
class AnfuehrerWahl extends StatefulWidget {
  final SpielDeckUmgebung umgebung;
  final DeckFormat format;

  /// Fuer den zweiten Commander: nur, was zu diesem passt.
  final DruckKarte? zu;

  const AnfuehrerWahl({super.key, required this.umgebung, required this.format, this.zu});

  static Future<DruckKarte?> waehlen(
    BuildContext context,
    SpielDeckUmgebung umgebung,
    DeckFormat format, {
    DruckKarte? zu,
  }) =>
      Navigator.of(context).push<DruckKarte>(MaterialPageRoute(
        builder: (_) => AnfuehrerWahl(umgebung: umgebung, format: format, zu: zu),
      ));

  @override
  State<AnfuehrerWahl> createState() => _AnfuehrerWahlState();
}

class _AnfuehrerWahlState extends State<AnfuehrerWahl> {
  final TextEditingController _suche = TextEditingController();
  late final List<DruckKarte> _eigene;
  String? _fuer;
  List<DruckKarte> _treffer = const [];

  SpielDeckUmgebung get u => widget.umgebung;

  bool _passt(SpielKarte k) {
    final bit = widget.format.bit, zu = widget.zu?.karte;
    if (!SpielRegeln.darfAnfuehren(k, u.spiel)) return false;
    if (bit != null && k.formate & (1 << bit) == 0) return false;
    // Ein Hintergrund fuehrt nur zusammen mit einem Commander
    return zu == null ? u.spiel.id != 'mtg' || k.hat(Merkmal.kommandeur) : k != zu && SpielRegeln.passenZusammen(zu, k);
  }

  @override
  void initState() {
    super.initState();
    _eigene = [
      for (final k in u.katalog.spielkarten)
        if (_passt(k) && (u.spiel.id == 'fw' || u.besitz(k.drucke.first) > 0)) SpielKatalog.vorzeigedruck(k),
    ]..sort((a, b) {
        final c = (u.besitz(b) > 0 ? 1 : 0) - (u.besitz(a) > 0 ? 1 : 0);
        return c != 0 ? c : a.ordnung.compareTo(b.ordnung);
      });
  }

  @override
  void dispose() {
    _suche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wort = anfuehrerWort(u.spiel), anfrage = _suche.text.trim();
    if (anfrage != _fuer) {
      _fuer = anfrage;
      _treffer = anfrage.isEmpty ? _eigene : u.katalog.suchen(anfrage, nur: _passt);
    }
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(backgroundColor: kSurface, title: Text('$wort wählen', style: const TextStyle(fontSize: 16))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: SuchFeld(
              controller: _suche,
              hinweis: 'Name, deutsch oder englisch …',
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (anfrage.isEmpty && u.spiel.id != 'fw')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Text(
                _eigene.isEmpty
                    ? 'In deiner Sammlung liegt noch kein passender $wort. Such nach einem Namen.'
                    : 'Aus deiner Sammlung. Für alle anderen such nach dem Namen.',
                style: const TextStyle(fontSize: 11.5, color: kDim),
              ),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              itemCount: _treffer.length,
              itemBuilder: (context, i) {
                final k = _treffer[i];
                final hat = u.besitz(k);
                return _SuchZeile(
                  karte: k,
                  unten: [if (u.spiel.vieleAusgaben) k.nameDe ?? k.typText else k.baseId, if (hat > 0) '×$hat im Besitz'].join(' · '),
                  hinten: SpielFarbPunkte(u.spiel, u.spiel.id == 'mtg' ? k.karte.identitaet : k.karte.farben),
                  onTap: () => Navigator.of(context).pop(k),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
