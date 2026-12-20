import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_model.dart';
import 'card_versions.dart';
import 'widgets.dart';

/// Links auf Cardmarket: die Angebote einer Version, nur von Verkaeufern aus Deutschland.
///
/// Eine eigene Angebotsliste kann die App nicht zeigen. Einzelne Angebote gibt Cardmarket
/// nur ueber die geschlossene API oder die Website heraus (ENTWICKLUNG.md, Abschnitt 6).
/// Deshalb oeffnet sie Cardmarkets eigene Produktseite, mit schon gesetztem Filter.
///
/// Das Format stammt aus go-cardmarket (`BuildURL`): `/Products?idProduct=` leitet auf die
/// Produktseite weiter und nimmt einfache Parameter wie `sellerCountry` dabei mit.
class CardmarketLink {
  static const _kanal = MethodChannel('de.feyzaras.onepiece_scanner/links');

  /// Cardmarkets Nummer fuer Deutschland im Filter "Verkaeuferland" (Austria=1 ... Germany=7).
  static const deutschland = 7;

  static const _host = 'www.cardmarket.com';
  static const _pfad = '/de/OnePiece/Products';

  /// Produktseite einer Version, nur Angebote von Verkaeufern aus Deutschland.
  static String angebote(int idProduct) =>
      Uri.https(_host, _pfad, {'idProduct': '$idProduct', 'sellerCountry': '$deutschland'}).toString();

  /// Suche nach einer Kartennummer, wenn keine Version bekannt ist.
  static String suche(String nummer) => Uri.https(_host, '$_pfad/Search', {'searchString': nummer}).toString();

  /// Oeffnet die Adresse als Browser-Tab ueber der App. false, wenn es keinen Browser gibt.
  static Future<bool> oeffnen(String url) async {
    try {
      return await _kanal.invokeMethod<bool>('oeffnen', {'url': url}) ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Die Cardmarket-Produktnummer, die fuer eine Karte gilt. Es ist dieselbe Version, nach
/// der sich ihr Preis richtet: die eigene Wahl, sonst die automatische, sonst die aus dem
/// Katalog. Null, wenn keine bekannt ist.
///
/// Eine Wahl zaehlt nur, wenn es die Version noch gibt - wie beim Preis.
int? produktFuer(OpCard karte, List<KartenVersion> versionen, {int? wahl}) {
  if (wahl != null && versionen.any((v) => v.idProduct == wahl)) return wahl;
  for (final v in versionen) {
    if (v.istStandardFuer(karte)) return v.idProduct;
  }
  return karte.price?.idProduct;
}

/// Oeffnet eine Cardmarket-Adresse. Klappt das nicht, bietet ein Dialog die Adresse zum
/// Kopieren an - ein Dialog statt einer SnackBar, weil die unter dem Kartenblatt laege.
Future<void> cardmarketOeffnen(BuildContext context, String url) async {
  if (await CardmarketLink.oeffnen(url) || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Kein Browser gefunden'),
      content: const Text('Die Cardmarket-Seite ließ sich nicht öffnen. '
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
/// Verkaeufern aus Deutschland. Ohne bekannte Version oeffnet er die Suche nach der Nummer.
class CardmarketAngebote extends StatelessWidget {
  final OpCard karte;

  /// Alle Cardmarket-Versionen der Nummer (leer, wenn es nichts zu waehlen gibt).
  final List<KartenVersion> versionen;

  /// Eigene Versionswahl (Produktnummer) oder null.
  final int? wahl;

  const CardmarketAngebote({super.key, required this.karte, required this.versionen, this.wahl});

  @override
  Widget build(BuildContext context) {
    final produkt = produktFuer(karte, versionen, wahl: wahl);
    final ausgabe = produkt == null ? null : versionen.where((v) => v.idProduct == produkt).firstOrNull?.ausgabe;
    final url = produkt == null ? CardmarketLink.suche(karte.baseId) : CardmarketLink.angebote(produkt);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: () => cardmarketOeffnen(context, url),
            icon: Icon(produkt == null ? Icons.search : Icons.storefront_outlined, size: 18),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            label: Text(produkt == null ? 'Auf Cardmarket suchen' : 'Angebote aus Deutschland'),
          ),
          const SizedBox(height: 4),
          Text(
            produkt == null
                ? 'Keine Cardmarket-Version bekannt – öffnet die Suche nach ${karte.baseId}'
                : ['Cardmarket', 'Verkäufer aus Deutschland', ?ausgabe].join(' · '),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: kDim),
          ),
        ],
      ),
    );
  }
}

/// Symbol an einer Versionszeile: oeffnet die Angebote genau dieser Version.
class AngeboteSymbol extends StatelessWidget {
  final int idProduct;

  const AngeboteSymbol({super.key, required this.idProduct});

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: () => cardmarketOeffnen(context, CardmarketLink.angebote(idProduct)),
        icon: const Icon(Icons.open_in_new, size: 16),
        color: kDim,
        tooltip: 'Angebote dieser Version aus Deutschland',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 40, height: 34),
      );
}
