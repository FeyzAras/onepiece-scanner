import 'package:flutter/material.dart';

import 'cardmarket_link.dart';
import 'spiel.dart';
import 'widgets.dart';

/// Zeile unten in der Uebersicht, die zu den Quellen fuehrt.
class QuellenZeile extends StatelessWidget {
  final Spiel spiel;
  const QuellenZeile({super.key, required this.spiel});

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => QuellenSeite(spiel: spiel))),
          icon: const Icon(Icons.info_outline, size: 16, color: kDim),
          label: const Text('Quellen und Hinweise', style: TextStyle(fontSize: 12, color: kDim)),
        ),
      );
}

/// Woher Karten, Bilder, Preise und Ranglisten stammen. Manche Quellen verlangen die Nennung
/// (CC BY), alle haben sie verdient.
class QuellenSeite extends StatelessWidget {
  final Spiel spiel;
  const QuellenSeite({super.key, required this.spiel});

  static const _rechte = {
    'op': 'One Piece © Eiichiro Oda/Shueisha, Toei Animation. Kartenspiel © Bandai.',
    'mtg': 'Magic: The Gathering, Karten und Bilder © Wizards of the Coast. Inoffizieller Fan-Inhalt nach der '
        'Fan Content Policy, von Wizards weder genehmigt noch unterstützt.',
    'pkm': 'Pokémon, Karten und Bilder © Nintendo, Creatures, GAME FREAK und The Pokémon Company.',
    'lor': 'Disney Lorcana, Karten und Bilder © Disney, Kartenspiel von Ravensburger. Inoffizielle App, von Disney und '
        'Ravensburger weder genehmigt noch unterstützt.',
    'fw': 'Dragon Ball Super © Bird Studio/Shueisha, Toei Animation. Kartenspiel © Bandai.',
    'ff': 'Final Fantasy, Karten und Bilder © Square Enix. Kartenspiel entwickelt mit Hobby Japan.',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(backgroundColor: kSurface, title: Text('Quellen · ${spiel.kurz}', style: const TextStyle(fontSize: 17))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 28),
        children: [
          for (final q in spiel.quellen)
            ListTile(
              title: Text(q.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              subtitle: Text(q.lizenz == null ? q.was : '${q.was} · Lizenz ${q.lizenz}',
                  style: const TextStyle(fontSize: 12, color: kDim)),
              trailing: const Icon(Icons.open_in_new, size: 17, color: kDim),
              onTap: () => seiteOeffnen(context, q.url, name: q.name),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Text(
              'Die Stufen S bis D in den Ranglisten berechnet diese App aus den genannten Daten.\n\n'
              '${_rechte[spiel.id] ?? ''}\n\n'
              'Die Logos der Spiele sind Marken ihrer Hersteller und dienen hier nur zur Kennzeichnung.\n\n'
              'Private App ohne Werbung. Keine Verbindung zu Herstellern oder Cardmarket.',
              style: const TextStyle(fontSize: 12, color: kDim, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
