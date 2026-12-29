import 'package:flutter/material.dart';

import 'spiel.dart';

/// Das Logo eines Spiels auf einer Platte. Fast alle Schriftzuege sind dunkel und brauchen
/// hellen Grund. Den Namen liest der Screenreader aus dem Text daneben.
class SpielLogo extends StatelessWidget {
  static const _hell = Color(0xFFF4F1EA);
  static const _dunkel = Color(0xFF101218);

  final Spiel spiel;
  final double breite;
  final double hoehe;

  const SpielLogo(this.spiel, {super.key, this.breite = 118, this.hoehe = 64});

  @override
  Widget build(BuildContext context) => Container(
        width: breite,
        height: hoehe,
        padding: EdgeInsets.symmetric(horizontal: breite * 0.075, vertical: hoehe * 0.11),
        decoration: BoxDecoration(
          color: spiel.logoAufDunkel ? _dunkel : _hell,
          borderRadius: BorderRadius.circular(hoehe * 0.2),
        ),
        child: Image.asset(
          spiel.logo,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => Icon(spiel.zeichen, color: spiel.farbe, size: hoehe * 0.47),
        ),
      );
}
