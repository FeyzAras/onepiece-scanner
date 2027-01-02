import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'card_model.dart';

const kBg = Color(0xFF0B0D10);
const kSurface = Color(0xFF15181D);
const kRow = Color(0xFF1D2128);
const kChip = Color(0xFF2A2F38);
const kAccent = Color(0xFFE0383D);
const kGold = Color(0xFFFFB703);
const kDim = Color(0xFF9AA1AC);
const kOk = Color(0xFF3DDC84);

// Diagrammfarben - mit dem Palettenpruefer der dataviz-Regeln nachgerechnet, nicht geschaetzt.
// kGold (#FFB703) liegt bei OKLCH-Helligkeit 0,825; fuer Datenmarkierungen auf dunklem Grund
// gilt 0,48 bis 0,67, sonst gleisst die Linie neben allem anderen. Deshalb derselbe Farbton,
// abgestuft auf 0,66. Kontrast zu kSurface und kRow jeweils ueber 3:1.

/// Linien, Flaechen und Fortschrittsbalken in Diagrammen.
const kChartLinie = Color(0xFFBD8701);

/// "Komplett" bei Fortschrittsbalken. Neben kChartLinie bei Rot-Gruen-Sehschwaeche nur
/// knapp unterscheidbar (Delta E 7,5) - deshalb nie allein, immer mit Haken und Wort.
const kChartGut = Color(0xFF01AE61);

/// Hilfslinien: eine Stufe neben der Flaeche, haarduenn, durchgezogen.
const kGitter = Color(0xFF262B33);

/// Kartenbild im richtigen Seitenverhaeltnis, mit Zwischenspeicher auf dem Geraet.
class CardImage extends StatelessWidget {
  final OpCard card;
  final double width;
  final BorderRadius? radius;

  const CardImage({super.key, required this.card, required this.width, this.radius});

  @override
  Widget build(BuildContext context) {
    final height = width * 88 / 63;
    final placeholder = Container(width: width, height: height, color: const Color(0xFF2B313A));
    // In Listen reicht das kleine Bild - bei Magic ein Zehntel der Datenmenge
    final url = width <= 130 ? card.imgKlein ?? card.img : card.img;
    final image = url == null
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          );
    return ClipRRect(borderRadius: radius ?? BorderRadius.circular(7), child: image);
  }
}

/// Kartenbild im Vollbild, zum Heranzoomen.
class FullScreenCard extends StatelessWidget {
  final OpCard card;
  const FullScreenCard({super.key, required this.card});

  static void show(BuildContext context, OpCard card) {
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => FullScreenCard(card: card),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${card.name} · ${card.id}', style: const TextStyle(fontSize: 15)),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: card.img == null
              ? const Icon(Icons.image_not_supported_outlined, size: 64, color: kDim)
              : CachedNetworkImage(
                  imageUrl: card.img!,
                  fit: BoxFit.contain,
                  placeholder: (_, _) => const CircularProgressIndicator(),
                  errorWidget: (_, _, _) =>
                      const Icon(Icons.image_not_supported_outlined, size: 64, color: kDim),
                ),
        ),
      ),
    );
  }
}

/// Kleines Etikett, z.B. "Nummer + Name" oder "×3".
class Chip2 extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;
  final double fontSize;

  const Chip2(this.text, {super.key, this.background = kChip, this.foreground = kDim, this.fontSize = 10});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: fontSize, color: foreground, fontWeight: FontWeight.w600)),
    );
  }
}

/// "1 Karte", "3 Karten".
String kartenZahl(int n) => n == 1 ? '1 Karte' : '${tausender(n)} Karten';

/// "Es fehlt 1 Karte", "Es fehlen 3 Karten".
String esFehlen(int n) => n == 1 ? 'Es fehlt 1 Karte' : 'Es fehlen ${tausender(n)} Karten';

/// "1 Hinweis", "3 Hinweise" zu einem Deck.
String hinweise(int n) => n == 1 ? '1 Hinweis' : '$n Hinweise';

/// 103854 -> "103.854".
String tausender(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');

/// Euro im deutschen Format: "0,17 €", "1.234,56 €".
///
/// Frueher "1234.56 €" mit Dezimalpunkt - in einer deutschen App falsch, und ab vierstelligen
/// Sammlungswerten schwer zu lesen.
String formatEuro(double value) {
  final cent = (value.abs() * 100).round();
  final ziffern = (cent ~/ 100).toString();
  final euro = StringBuffer();
  for (var i = 0; i < ziffern.length; i++) {
    if (i > 0 && (ziffern.length - i) % 3 == 0) euro.write('.');
    euro.write(ziffern[i]);
  }
  final rest = (cent % 100).toString().padLeft(2, '0');
  return '${value < 0 && cent > 0 ? '−' : ''}$euro,$rest €';
}
