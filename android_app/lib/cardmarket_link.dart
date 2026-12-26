import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_model.dart';
import 'card_versions.dart';
import 'druck_karte.dart';
import 'spiel.dart';
import 'widgets.dart';

/// Links auf Cardmarket: die Angebote einer Version, nur von Verkaeufern aus Deutschland.
///
/// Eine eigene Angebotsliste kann die App nicht zeigen. Einzelne Angebote gibt Cardmarket
/// nur ueber die geschlossene API oder die Website heraus (ENTWICKLUNG.md, Abschnitt 6).
/// Deshalb oeffnet sie Cardmarkets eigene Produktseite, mit schon gesetztem Filter:
/// `/de/OnePiece/Products/Singles/<Ausgabe>/<Karte>[-V<n>]?sellerCountry=7`.
///
/// Die Adressteile kommen mit den Versionen (scripts/cardmarket-adressen.js). Die Kurzform
/// `/Products?idProduct=` aus v0.16.0 fuehrte bei One Piece auf die Anmeldung. Ist die Seite
/// einer Version nicht sicher bekannt, oeffnet der Knopf die Uebersicht aller Versionen der
/// Karte - geraten wird nicht. Ohne bekannte Version bleibt die Suche nach der Nummer.
///
/// Die anderen Spiele haben eigene Wege, siehe [zielFuerDruck].
class CardmarketLink {
  static const _kanal = MethodChannel('de.feyzaras.onepiece_scanner/links');

  /// Cardmarkets Nummer fuer Deutschland im Filter "Verkaeuferland" (Austria=1 ... Germany=7).
  static const deutschland = 7;

  static const _host = 'www.cardmarket.com';
  static String _pfad(Spiel spiel) => '/de/${spiel.cardmarket}';

  /// Produktseite einer Version, nur Angebote von Verkaeufern aus Deutschland.
  static String angebote(String ausgabePfad, String produktPfad, {Spiel spiel = Spiel.onePiece, bool foil = false}) =>
      Uri.https(
        _host,
        '${_pfad(spiel)}/Products/Singles/$ausgabePfad/$produktPfad',
        {'sellerCountry': '$deutschland', if (foil) 'isFoil': 'Y'},
      ).toString();

  /// Kurzadresse eines Produkts. Cardmarket leitet sie bei Magic auf die Produktseite um; bei
  /// One Piece fuehrte sie auf die Anmeldung - nur verwenden, wo sie belegt ist.
  static String produkt(int idProduct, {required Spiel spiel, bool foil = false}) => Uri.https(
        _host,
        '${_pfad(spiel)}/Products',
        {'idProduct': '$idProduct', 'sellerCountry': '$deutschland', if (foil) 'isFoil': 'Y'},
      ).toString();

  /// Karten einer Ausgabe, deren Name so lautet.
  static String inAusgabe(int idExpansion, String name, {required Spiel spiel}) => Uri.https(
        _host,
        '${_pfad(spiel)}/Products/Singles',
        {'idExpansion': '$idExpansion', 'searchString': name},
      ).toString();

  /// Uebersicht aller Versionen einer Karte - [kartenPfad] ohne V-Zusatz.
  static String versionen(String kartenPfad, {Spiel spiel = Spiel.onePiece}) =>
      Uri.https(_host, '${_pfad(spiel)}/Cards/$kartenPfad/Versions').toString();

  /// Suche nach einer Kartennummer oder einem Namen, wenn keine Version bekannt ist.
  static String suche(String nummer, {Spiel spiel = Spiel.onePiece}) =>
      Uri.https(_host, '${_pfad(spiel)}/Products/Search', {'searchString': nummer}).toString();

  /// Oeffnet die Adresse als Browser-Tab ueber der App. false, wenn es keinen Browser gibt.
  static Future<bool> oeffnen(String url) async {
    try {
      return await _kanal.invokeMethod<bool>('oeffnen', {'url': url}) ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Welche Cardmarket-Seite ein Link oeffnet.
enum CardmarketSeite {
  /// Die Produktseite der Version, gefiltert auf Verkaeufer aus Deutschland.
  angebote,

  /// Alle Versionen der Karte - die Seite der Version selbst ist nicht sicher bekannt.
  versionen,

  /// Karten dieses Namens in der richtigen Ausgabe.
  inAusgabe,

  /// Die Suche nach der Kartennummer - keine Version bekannt.
  suche,
}

typedef CardmarketZiel = ({String url, CardmarketSeite seite});

/// Die Version, die fuer eine Karte gilt - dieselbe, nach der sich ihr Preis richtet: die
/// eigene Wahl, sonst die automatische, sonst die des Katalogpreises. Null, wenn keine davon
/// in der Liste steht.
///
/// Eine Wahl zaehlt nur, wenn es die Version noch gibt - wie beim Preis.
KartenVersion? versionFuer(OpCard karte, List<KartenVersion> versionen, {int? wahl}) {
  if (wahl != null) {
    for (final v in versionen) {
      if (v.idProduct == wahl) return v;
    }
  }
  for (final v in versionen) {
    if (v.istStandardFuer(karte)) return v;
  }
  final katalog = karte.price?.idProduct;
  if (katalog != null) {
    for (final v in versionen) {
      if (v.idProduct == katalog) return v;
    }
  }
  return null;
}

/// Wohin der Link zu einer Version fuehrt: auf ihre Produktseite, wenn Ausgabe und V-Nummer
/// sicher bekannt sind, sonst auf die Versions-Uebersicht der Karte. Ohne Version oder ohne
/// Adressteile (Datenstand vor v0.16.1) auf die Suche nach [nummer].
CardmarketZiel zielFuer(String nummer, KartenVersion? version, {Spiel spiel = Spiel.onePiece}) {
  final ausgabe = version?.ausgabePfad, produkt = version?.produktPfad, karte = version?.kartenPfad;
  if (ausgabe != null && produkt != null) {
    return (url: CardmarketLink.angebote(ausgabe, produkt, spiel: spiel), seite: CardmarketSeite.angebote);
  }
  if (karte != null) return (url: CardmarketLink.versionen(karte, spiel: spiel), seite: CardmarketSeite.versionen);
  return (url: CardmarketLink.suche(nummer, spiel: spiel), seite: CardmarketSeite.suche);
}

/// Wohin der Link bei Magic, Pokémon, Lorcana und Final Fantasy fuehrt. Dort ist jeder Druck ein eigenes
/// Produkt, eine Versionswahl gibt es nicht:
///
/// * Lorcana: LorcanaJSON nennt die genaue Adresse der Produktseite.
/// * Magic: die Kurzadresse mit der Produktnummer; Cardmarket leitet sie auf die Seite um.
/// * Pokémon: Ob die Kurzadresse dort geht, ist nicht belegt. Deshalb die Trefferliste in der
///   richtigen Ausgabe.
/// * Final Fantasy: Cardmarket nennt die Nummer im Namen ("Auron (30-001)"). Die Suche danach
///   zeigt normale Karte, Full Art und Nachdrucke nebeneinander.
CardmarketZiel zielFuerDruck(DruckKarte k) {
  final spiel = k.spiel;
  final pfad = k.cardmarketPfad?.split('/');
  if (pfad != null && pfad.length == 2) {
    return (url: CardmarketLink.angebote(pfad[0], pfad[1], spiel: spiel, foil: k.foil), seite: CardmarketSeite.angebote);
  }
  if (spiel.id == Spiel.magic.id && k.idProduct != 0) {
    return (url: CardmarketLink.produkt(k.idProduct, spiel: spiel, foil: k.foil), seite: CardmarketSeite.angebote);
  }
  if (spiel.id == Spiel.pokemon.id && k.set.idExpansion != 0) {
    return (url: CardmarketLink.inAusgabe(k.set.idExpansion, k.name, spiel: spiel), seite: CardmarketSeite.inAusgabe);
  }
  return (url: CardmarketLink.suche(_suchwort(k), spiel: spiel), seite: CardmarketSeite.suche);
}

/// Wonach auf Cardmarket gesucht wird: die Nummer, wenn sie auf jeder Ausgabe steht, sonst der Name.
String _suchwort(OpCard k) => switch (k) {
      DruckKarte(:final karte) when k.spiel.vieleAusgaben => karte.nummer.isEmpty ? k.name : karte.nummer,
      _ => k.baseId,
    };

/// Oeffnet eine Cardmarket-Adresse. Klappt das nicht, bietet ein Dialog die Adresse zum
/// Kopieren an - ein Dialog statt einer SnackBar, weil die unter dem Kartenblatt laege.
Future<void> cardmarketOeffnen(BuildContext context, String url) => seiteOeffnen(context, url, name: 'Cardmarket-Seite');

/// Oeffnet eine beliebige https-Adresse als Browser-Tab, mit demselben Ersatzweg.
Future<void> seiteOeffnen(BuildContext context, String url, {String name = 'Seite'}) async {
  if (await CardmarketLink.oeffnen(url) || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Kein Browser gefunden'),
      content: Text('Die $name ließ sich nicht öffnen. '
          'Du kannst die Adresse kopieren und selbst aufrufen.'),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Adresse kopieren'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Schließen')),
      ],
    ),
  );
}

/// Knopf in den Kartendetails: die Angebote der geltenden Version auf Cardmarket, nur von
/// Verkaeufern aus Deutschland. Ist ihre Seite nicht sicher bekannt, oeffnet er die
/// Uebersicht aller Versionen der Karte, ohne bekannte Version die Suche nach der Nummer.
class CardmarketAngebote extends StatelessWidget {
  final OpCard karte;

  /// Alle Cardmarket-Versionen der Nummer (leer, wenn keine bekannt ist).
  final List<KartenVersion> versionen;

  /// Eigene Versionswahl (Produktnummer) oder null.
  final int? wahl;

  const CardmarketAngebote({super.key, required this.karte, required this.versionen, this.wahl});

  @override
  Widget build(BuildContext context) {
    final k = karte;
    final version = versionFuer(k, versionen, wahl: wahl);
    final ziel = k is DruckKarte && k.spiel.vieleAusgaben ? zielFuerDruck(k) : zielFuer(k.baseId, version, spiel: k.spiel);
    final ausgabe = version?.ausgabe ?? (k is DruckKarte ? k.set.name : null);
    final (symbol, text, zeile) = switch (ziel.seite) {
      CardmarketSeite.angebote => (
          Icons.storefront_outlined,
          'Angebote aus Deutschland',
          ['Cardmarket', 'Verkäufer aus Deutschland', ?ausgabe].join(' · '),
        ),
      CardmarketSeite.versionen => (
          Icons.layers_outlined,
          'Alle Versionen auf Cardmarket',
          'Seite dieser Version nicht sicher bekannt – dort die Version '
              '${version == null ? '' : 'aus ${version.ausgabe} '}wählen',
        ),
      CardmarketSeite.inAusgabe => (
          Icons.storefront_outlined,
          'Auf Cardmarket ansehen',
          'Öffnet „${karte.name}" in $ausgabe – dort die Karte antippen',
        ),
      CardmarketSeite.suche => (
          Icons.search,
          'Auf Cardmarket suchen',
          k is DruckKarte && k.spiel.vieleAusgaben && k.karte.nummer.isNotEmpty
              ? 'Öffnet die Suche nach ${_suchwort(k)} – dort die Karte antippen'
              : 'Keine Cardmarket-Version bekannt – öffnet die Suche nach '
                  '${k.spiel.vieleAusgaben ? '„${k.name}"' : k.baseId}',
        ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: () => cardmarketOeffnen(context, ziel.url),
            icon: Icon(symbol, size: 18),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            label: Text(text),
          ),
          const SizedBox(height: 4),
          Text(zeile, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: kDim)),
        ],
      ),
    );
  }
}

/// Symbol an einer Versionszeile: oeffnet die Angebote genau dieser Version - oder, ist ihre
/// Seite nicht sicher bekannt, die Uebersicht aller Versionen der Karte.
class AngeboteSymbol extends StatelessWidget {
  final KartenVersion version;

  /// Kartennummer, fuer die Suche bei einem Datenstand ohne Adressteile.
  final String nummer;
  final Spiel spiel;

  const AngeboteSymbol({super.key, required this.version, required this.nummer, this.spiel = Spiel.onePiece});

  @override
  Widget build(BuildContext context) {
    final ziel = zielFuer(nummer, version, spiel: spiel);
    return IconButton(
      onPressed: () => cardmarketOeffnen(context, ziel.url),
      icon: const Icon(Icons.open_in_new, size: 16),
      color: kDim,
      tooltip: switch (ziel.seite) {
        CardmarketSeite.angebote => 'Angebote dieser Version aus Deutschland',
        CardmarketSeite.versionen => 'Alle Versionen auf Cardmarket – Seite dieser Version nicht sicher bekannt',
        CardmarketSeite.inAusgabe || CardmarketSeite.suche => 'Auf Cardmarket nach $nummer suchen',
      },
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 34),
    );
  }
}
