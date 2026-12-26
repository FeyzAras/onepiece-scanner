import 'druck_karte.dart';
import 'final_fantasy.dart';
import 'my_decks.dart';
import 'spiel.dart';
import 'spiel_meta.dart';

/// Merkmale im Katalog (SpielKarte.merkmale) - je Spiel andere Bedeutung.
class Merkmal {
  // Magic
  static const kommandeur = 1;
  static const partner = 2;
  static const hintergrund = 4;
  static const gameChanger = 8;
  static const standardland = 16;

  // Pokémon
  static const basis = 1;
  static const basisEnergie = 2;
  static const assKlasse = 4;
  static const strahlend = 8;

  // Final Fantasy
  static const exBurst = 1;
  static const limitBreak = 2;
}

/// Ein Spielformat mit seinen Regeln zum Deckbau.
class DeckFormat {
  final String id;
  final String name;

  /// Karten im Deck, bei Commander samt Commander.
  final int groesse;

  /// Genau so viele - sonst mindestens.
  final bool genau;

  /// Erlaubte Exemplare je Karte.
  final int kopien;

  /// Bit im Katalog (SpielKarte.formate), das die Karte erlaubt. Null = keine Pruefung.
  final int? bit;

  /// Bit der auf ein Exemplar beschraenkten Karten (Vintage).
  final int? beschraenktBit;

  /// Das Deck braucht einen Commander bzw. Leader.
  final bool anfuehrer;

  const DeckFormat(
    this.id,
    this.name, {
    required this.groesse,
    this.genau = false,
    this.kopien = 4,
    this.bit,
    this.beschraenktBit,
    this.anfuehrer = false,
  });

  /// Formate eines Spiels, das naheliegende zuerst.
  static List<DeckFormat> von(Spiel spiel) => switch (spiel.id) {
        'mtg' => const [
            DeckFormat('commander', 'Commander', groesse: 100, genau: true, kopien: 1, bit: 6, anfuehrer: true),
            DeckFormat('standard', 'Standard', groesse: 60, bit: 0),
            DeckFormat('pioneer', 'Pioneer', groesse: 60, bit: 1),
            DeckFormat('modern', 'Modern', groesse: 60, bit: 2),
            DeckFormat('legacy', 'Legacy', groesse: 60, bit: 3),
            DeckFormat('vintage', 'Vintage', groesse: 60, bit: 4, beschraenktBit: 9),
            DeckFormat('pauper', 'Pauper', groesse: 60, bit: 5),
            DeckFormat('premodern', 'Premodern', groesse: 60, bit: 7),
            DeckFormat('duel', 'Duel Commander', groesse: 100, genau: true, kopien: 1, bit: 8, anfuehrer: true),
          ],
        'pkm' => const [
            DeckFormat('standard', 'Standard', groesse: 60, genau: true, bit: 0),
            DeckFormat('expanded', 'Expanded', groesse: 60, genau: true, bit: 1),
            DeckFormat('frei', 'Ohne Formatprüfung', groesse: 60, genau: true),
          ],
        'lor' => const [
            DeckFormat('core', 'Core Constructed', groesse: 60, bit: 0),
            DeckFormat('infinity', 'Infinity', groesse: 60, bit: 1),
          ],
        'fw' => const [DeckFormat('standard', 'Constructed', groesse: 50, genau: true, anfuehrer: true)],
        'ff' => const [DeckFormat('standard', 'Standard', groesse: 50, genau: true, kopien: 3)],
        _ => const [],
      };

  static DeckFormat finde(Spiel spiel, String? id) {
    final alle = von(spiel);
    return alle.firstWhere((f) => f.id == id, orElse: () => alle.first);
  }

  /// Unser Format zu einem Format der Ranglisten ("cEDH", "MO", "STANDARD" ...).
  static String? ausMeta(Spiel spiel, String metaFormat) => switch ((spiel.id, metaFormat)) {
        ('mtg', 'CMD' || 'cEDH') => 'commander',
        ('mtg', 'EDH') => 'duel',
        ('mtg', 'ST') => 'standard',
        ('mtg', 'PI') => 'pioneer',
        ('mtg', 'MO') => 'modern',
        ('mtg', 'LE') => 'legacy',
        ('mtg', 'VI') => 'vintage',
        ('mtg', 'PAU') => 'pauper',
        ('mtg', 'PREM') => 'premodern',
        ('pkm', 'STANDARD') => 'standard',
        ('pkm', 'EXPANDED') => 'expanded',
        ('pkm', _) => 'frei',
        ('lor', _) => 'infinity',
        _ => null,
      };

  /// Final Fantasy: So viele Karten fasst das Limit-Break-Deck neben den 50 (Tournament Rules 6-1).
  static const limitBreakKarten = 8;

  /// Was die App prueft - steht im Deck-Editor, damit niemand mehr erwartet.
  static String regelText(Spiel spiel, DeckFormat f) => switch (spiel.id) {
        'mtg' when f.anfuehrer => 'Geprüft: genau 100 Karten mit Commander, jede nur einmal (außer Standardländern), '
            'Farbidentität des Commanders und die Bannliste des Formats.',
        'mtg' => 'Geprüft: mindestens 60 Karten, höchstens 4 je Karte (außer Standardländern), im Format erlaubt. '
            'Das Sideboard verwaltet die App nicht.',
        'pkm' => 'Geprüft: genau 60 Karten, höchstens 4 mit gleichem Namen (außer Basis-Energien), mindestens ein '
            'Basis-Pokémon, höchstens eine ASS-KLASSE und ein Strahlendes Pokémon'
            '${f.bit == null ? '' : ', im Format erlaubt'}.',
        'lor' => 'Geprüft: mindestens 60 Karten, höchstens 4 je Karte, höchstens zwei Tinten, im Format erlaubt.',
        'fw' => 'Geprüft: 1 Leader und genau 50 Karten, höchstens 4 je Kartennummer, nur Farben des Leaders. '
            'Nicht geprüft: Sperrlisten.',
        'ff' => 'Geprüft: genau 50 Karten, höchstens 3 je Kartennummer, dazu bis zu $limitBreakKarten Limit-Break-Karten. '
            'Nicht geprüft: Sperrliste und die Formate Title, L3 und L6.',
        _ => '',
      };
}

/// Ergebnis der Pruefung eines eigenen Decks.
class SpielPruefung {
  final DeckFormat format;

  /// Commander bzw. Leader, bei Partnern zwei.
  final List<DruckKarte> anfuehrer;

  /// Karten, die auf die Deckgroesse zaehlen.
  final int anzahl;

  /// Was fehlt oder falsch ist, in Klartext.
  final List<String> meldungen;

  /// Hinweis je Karten-ID, z.B. "in Modern nicht erlaubt".
  final Map<String, String> jeKarte;

  /// Wissenswertes, das kein Fehler ist (Game Changer).
  final List<String> hinweise;

  const SpielPruefung({
    required this.format,
    required this.anfuehrer,
    required this.anzahl,
    required this.meldungen,
    required this.jeKarte,
    this.hinweise = const [],
  });

  bool get gueltig => meldungen.isEmpty;
}

class SpielRegeln {
  static SpielPruefung pruefen(MeinDeck deck, SpielKatalog katalog) {
    final spiel = katalog.spiel;
    final f = DeckFormat.finde(spiel, deck.format);
    final anfuehrer = [for (final id in [?deck.leaderId, ?deck.partnerId]) ?katalog.karte(id)];
    final meldungen = <String>[];
    final jeKarte = <String, String>{};
    final hinweise = <String>[];

    final karten = <DruckKarte, int>{};
    final unbekannt = <String>[];
    deck.karten.forEach((id, n) {
      final k = katalog.karte(id);
      k == null ? unbekannt.add(id) : karten[k] = n;
    });

    int zaehle(int merkmal) {
      var n = 0;
      karten.forEach((k, a) => n += k.karte.hat(merkmal) ? a : 0);
      return n;
    }

    // Commander zaehlen bei Magic zu den 100 Karten, der Leader bei Fusion World und das
    // Limit-Break-Deck bei Final Fantasy nicht zu den 50
    final limitBreak = spiel.id == 'ff' ? zaehle(Merkmal.limitBreak) : 0;
    final anzahl = deck.anzahl + (spiel.id == 'mtg' && f.anfuehrer ? anfuehrer.length : 0) - limitBreak;

    if (f.anfuehrer) {
      if (anfuehrer.isEmpty) {
        meldungen.add(spiel.id == 'mtg' ? 'Es fehlt ein Commander.' : 'Es fehlt ein Leader.');
      }
      for (final a in anfuehrer) {
        if (!darfAnfuehren(a.karte, spiel)) meldungen.add('${a.name} kann kein ${spiel.id == 'mtg' ? 'Commander' : 'Leader'} sein.');
        if (f.bit != null && a.karte.formate & (1 << f.bit!) == 0) meldungen.add('${a.name} ist in ${f.name} nicht erlaubt.');
      }
      if (anfuehrer.length == 2 && !passenZusammen(anfuehrer[0].karte, anfuehrer[1].karte)) {
        meldungen.add('Zwei Commander gehen nur mit „Partner" oder einem Hintergrund.');
      }
    }

    if (anzahl < f.groesse) {
      meldungen.add('Noch ${f.groesse - anzahl} Karten bis ${f.groesse}.');
    } else if (f.genau && anzahl > f.groesse) {
      meldungen.add('${anzahl - f.groesse} Karten zu viel — erlaubt sind genau ${f.groesse}.');
    }

    // Kopien je Spielkarte. Bei Pokémon zaehlt der Name, auch ueber verschiedene Karten hinweg.
    final jeSchluessel = <String, int>{};
    final grenzen = <String, int>{};
    karten.forEach((k, n) {
      final s = zaehlSchluessel(k.karte, spiel);
      jeSchluessel[s] = (jeSchluessel[s] ?? 0) + n;
      grenzen[s] = grenze(k.karte, spiel, f);
    });
    final zuViele = {for (final e in jeSchluessel.entries) if (e.value > grenzen[e.key]!) e.key};
    if (zuViele.isNotEmpty) {
      meldungen.add('${zuViele.length} Karte(n) zu oft im Deck — höchstens ${f.kopien} je Karte.');
    }

    final erlaubteFarben = {for (final a in anfuehrer) ...(spiel.id == 'mtg' ? a.karte.identitaet : a.karte.farben)};
    var falscheFarbe = 0, verboten = 0, falscheArt = 0;
    karten.forEach((k, n) {
      final s = k.karte;
      if (zuViele.contains(zaehlSchluessel(s, spiel))) jeKarte[k.id] = 'höchstens ${grenzen[zaehlSchluessel(s, spiel)]}× erlaubt';
      if (f.bit != null && s.formate & (1 << f.bit!) == 0) {
        verboten++;
        jeKarte[k.id] = 'in ${f.name} nicht erlaubt';
      } else if (f.anfuehrer && anfuehrer.isNotEmpty && !farbePasst(s, erlaubteFarben, spiel)) {
        falscheFarbe++;
        jeKarte[k.id] = spiel.id == 'mtg' ? 'nicht in der Farbidentität' : 'Farbe passt nicht zum Leader';
      } else if (!_gehoertInsDeck(s, spiel)) {
        falscheArt++;
        jeKarte[k.id] = 'gehört nicht ins Deck';
      }
    });
    if (verboten > 0) meldungen.add('$verboten Karte(n) sind in ${f.name} nicht erlaubt.');
    if (falscheFarbe > 0) {
      meldungen.add(spiel.id == 'mtg'
          ? '$falscheFarbe Karte(n) außerhalb der Farbidentität des Commanders.'
          : '$falscheFarbe Karte(n) in einer Farbe, die der Leader nicht hat.');
    }
    if (falscheArt > 0) {
      meldungen.add('$falscheArt Karte(n), die nicht ins Deck gehören (${spiel.id == 'fw' ? 'Leader, Energie-Marker' : 'Marker'}).');
    }

    switch (spiel.id) {
      case 'pkm':
        if (karten.isNotEmpty && zaehle(Merkmal.basis) == 0) meldungen.add('Es fehlt ein Basis-Pokémon.');
        if (zaehle(Merkmal.assKlasse) > 1) meldungen.add('Höchstens eine ASS-KLASSE-Karte je Deck.');
        if (zaehle(Merkmal.strahlend) > 1) meldungen.add('Höchstens ein Strahlendes Pokémon je Deck.');
      case 'lor':
        final tinten = {for (final k in karten.keys) ...k.karte.farben};
        if (tinten.length > 2) {
          meldungen.add('${tinten.length} Tinten im Deck (${tinten.map(spiel.farbName).join(', ')}) — erlaubt sind zwei.');
        }
      case 'ff':
        const erlaubt = DeckFormat.limitBreakKarten;
        if (limitBreak > erlaubt) {
          meldungen.add('${limitBreak - erlaubt} Limit-Break-Karte(n) zu viel — erlaubt sind $erlaubt.');
        } else if (limitBreak > 0) {
          hinweise.add('Dazu $limitBreak von $erlaubt Limit-Break-Karten.');
        }
      case 'mtg' when f.id == 'commander':
        final gc = zaehle(Merkmal.gameChanger) + anfuehrer.where((a) => a.karte.hat(Merkmal.gameChanger)).length;
        if (gc > 0) hinweise.add('$gc Game Changer — mindestens Bracket ${gc > 3 ? 4 : 3}.');
    }
    if (unbekannt.isNotEmpty) meldungen.add('${unbekannt.length} Karte(n) unbekannt: ${unbekannt.take(5).join(', ')}.');

    return SpielPruefung(
      format: f,
      anfuehrer: anfuehrer,
      anzahl: anzahl,
      meldungen: meldungen,
      jeKarte: jeKarte,
      hinweise: hinweise,
    );
  }

  /// Kartenarten, die ins Deck duerfen - wo es auch andere gibt (Leader, Marker).
  static const _deckArten = {
    'fw': {'BATTLE', 'EXTRA'},
    'ff': {'FORWARD', 'BACKUP', 'SUMMON', 'MONSTER'},
  };

  static bool _gehoertInsDeck(SpielKarte k, Spiel spiel) => _deckArten[spiel.id]?.contains(k.art) ?? true;

  static bool darfAnfuehren(SpielKarte k, Spiel spiel) => switch (spiel.id) {
        'mtg' => k.hat(Merkmal.kommandeur) || k.hat(Merkmal.hintergrund),
        'fw' => k.art == 'LEADER',
        _ => false,
      };

  static bool passenZusammen(SpielKarte a, SpielKarte b) =>
      (a.hat(Merkmal.partner) && b.hat(Merkmal.partner)) || (a.hat(Merkmal.hintergrund) != b.hat(Merkmal.hintergrund));

  /// Alle Farben der Karte muessen erlaubt sein. Bei Magic gilt die Farbidentitaet.
  static bool farbePasst(SpielKarte k, Set<String> erlaubt, Spiel spiel) =>
      (spiel.id == 'mtg' ? k.identitaet : k.farben).every(erlaubt.contains);

  static String zaehlSchluessel(SpielKarte k, Spiel spiel) => spiel.id == 'pkm' ? k.name.toLowerCase() : k.schluessel;

  /// Hoechstzahl einer Karte in diesem Format.
  static int grenze(SpielKarte k, Spiel spiel, DeckFormat f) {
    if (k.hoechstens > 0) return k.hoechstens;
    if (f.beschraenktBit != null && k.formate & (1 << f.beschraenktBit!) != 0) return 1;
    return f.kopien;
  }

  /// Darf die Karte in dieses Deck? Fuer die Kartensuche im Editor.
  static bool passt(SpielKarte k, MeinDeck deck, SpielKatalog katalog) {
    final spiel = katalog.spiel;
    final f = DeckFormat.finde(spiel, deck.format);
    if (!_gehoertInsDeck(k, spiel)) return false;
    if (f.bit != null && k.formate & (1 << f.bit!) == 0) return false;
    if (f.anfuehrer) {
      final anfuehrer = [for (final id in [?deck.leaderId, ?deck.partnerId]) ?katalog.karte(id)];
      if (anfuehrer.isNotEmpty) {
        return farbePasst(k, {for (final a in anfuehrer) ...(spiel.id == 'mtg' ? a.karte.identitaet : a.karte.farben)}, spiel);
      }
    }
    return true;
  }

  /// Exemplare dieser Karte im Deck, alle Ausgaben zusammen.
  static int imDeck(MeinDeck deck, SpielKarte k, SpielKatalog katalog) {
    final s = zaehlSchluessel(k, katalog.spiel);
    var n = 0;
    deck.karten.forEach((id, a) {
      final d = katalog.karte(id);
      if (d != null && zaehlSchluessel(d.karte, katalog.spiel) == s) n += a;
    });
    return n;
  }
}

/// Deckliste als Text, lesen und schreiben.
class SpielDeckText {
  static final _zeileRe = RegExp(r'^(\d{1,3})\s*[xX]?\s*(.+)$');
  static final _magicAnhangRe = RegExp(r'\s*[(\[]([A-Za-z0-9]{2,6})[)\]]\s*([A-Za-z0-9\-★†]*)?.*$');
  static final _pokemonAnhangRe = RegExp(r'^(.*?)\s+([A-Z][A-Z0-9\-]{1,5})\s+([A-Z]{0,4}\d{1,3}[a-z]?)(?:\s+(?:PH|F))?$');
  static final _idRe = RegExp(r'^[A-Za-z0-9_.]{1,9}-\S+$');

  /// "1-182L Cloud": Bei Final Fantasy ist die Zahl am Anfang keine Anzahl.
  static final _nummerVornRe = RegExp(r'^\d{1,2}-\d{3}');

  /// Liest eine Deckliste. Verstanden werden die Schreibweisen der grossen Seiten:
  /// "1 Sol Ring", "1x Sol Ring (CMM) 396", "4 Charizard ex OBF 125", "4xFB01-001" und
  /// Abschnitte wie "Commander", "Deck", "Sideboard". Das Sideboard wird uebergangen.
  static ({Map<String, int> karten, List<String> kommandeure, List<String> nichtErkannt}) lesen(
    String text,
    SpielKatalog katalog,
  ) {
    final karten = <String, int>{};
    final kommandeure = <String>[];
    final nichtErkannt = <String>[];
    var abschnitt = '';
    for (final roh in text.split('\n')) {
      final zeile = roh.trim();
      if (zeile.isEmpty || zeile.startsWith('#') || zeile.startsWith('//')) continue;
      final kopf = zeile.toLowerCase().replaceAll(RegExp(r'[^a-zé]'), '');
      final m = katalog.spiel.id == 'ff' && _nummerVornRe.hasMatch(zeile) ? null : _zeileRe.firstMatch(zeile);
      if (m == null) {
        if (_abschnitte.containsKey(kopf)) {
          abschnitt = _abschnitte[kopf]!;
          continue;
        }
        // Eine Karte ohne Anzahl davor ist ein Exemplar
        final k = finde(zeile, katalog);
        if (k == null) {
          nichtErkannt.add(zeile);
        } else if (abschnitt == 'kommandeur') {
          kommandeure.add(k.id);
        } else if (abschnitt != 'seite') {
          karten[k.id] = (karten[k.id] ?? 0) + 1;
        }
        continue;
      }
      if (abschnitt == 'seite') continue;
      final n = int.parse(m.group(1)!);
      final k = n < 1 ? null : finde(m.group(2)!, katalog);
      if (k == null) {
        nichtErkannt.add(zeile);
      } else if (abschnitt == 'kommandeur' || (katalog.spiel.id == 'fw' && k.karte.art == 'LEADER')) {
        kommandeure.add(k.id);
      } else {
        karten[k.id] = (karten[k.id] ?? 0) + n;
      }
    }
    return (karten: karten, kommandeure: kommandeure, nichtErkannt: nichtErkannt);
  }

  /// Ist die Zeile nur eine Ueberschrift wie "Deck" oder "Pokémon: 12"?
  static bool istAbschnitt(String zeile) =>
      _abschnitte.containsKey(zeile.toLowerCase().replaceAll(RegExp(r'[^a-zé]'), ''));

  static const _abschnitte = {
    'commander': 'kommandeur',
    'commanders': 'kommandeur',
    'kommandeur': 'kommandeur',
    'leader': 'kommandeur',
    'deck': '',
    'main': '',
    'maindeck': '',
    'mainboard': '',
    'pokémon': '',
    'pokemon': '',
    'trainer': '',
    'energy': '',
    'energie': '',
    'creatures': '',
    'lands': '',
    'spells': '',
    'forwards': '',
    'backups': '',
    'summons': '',
    'monsters': '',
    'limitbreak': '',
    'lbdeck': '',
    'sideboard': 'seite',
    'maybeboard': 'seite',
    'tokens': 'seite',
  };

  /// Eine Karte aus Name, Name mit Ausgabe oder ID.
  static DruckKarte? finde(String text, SpielKatalog katalog) {
    var t = text.trim().replaceAll(RegExp(r'\s*\*F\*\s*$'), '').trim();
    if (t.isEmpty) return null;
    if (_idRe.hasMatch(t)) {
      final genau = katalog.karte(t);
      if (genau != null) return genau;
    }
    if (katalog.spiel.id == 'ff') {
      final k = FfNummern.finde(t, katalog);
      if (k != null) return k;
      // Ein Name allein genuegt nur, wenn ihn eine einzige Karte traegt - "Cloud" heissen Dutzende
      final eine = katalog.zumNamen(t);
      return eine == null ? null : SpielKatalog.vorzeigedruck(eine);
    }
    if (katalog.spiel.id == 'pkm') {
      final m = _pokemonAnhangRe.firstMatch(t);
      if (m != null) {
        final code = m.group(2)!.toUpperCase();
        final sets = katalog.sets.where((s) => s.kuerzel.toUpperCase() == code || s.code == code);
        for (final s in sets) {
          final name = falte(m.group(1)!);
          final treffer = s.aufgedruckt(m.group(3)!);
          for (final k in treffer) {
            if (falte(k.name) == name || (k.nameDe != null && falte(k.nameDe!) == name)) return k;
          }
          if (treffer.length == 1) return treffer.single;
        }
        t = m.group(1)!;
      }
    } else {
      final m = _magicAnhangRe.firstMatch(t);
      if (m != null && m.start > 0) {
        final name = t.substring(0, m.start);
        final set = katalog.jeCode[m.group(1)!.toUpperCase()];
        final spielkarte = katalog.zumNamen(name);
        if (set != null && spielkarte != null) {
          final nr = m.group(2) ?? '';
          final imSet = spielkarte.drucke.where((d) => d.set == set);
          final genau = imSet.where((d) => d.nr.toLowerCase() == nr.toLowerCase()).firstOrNull ?? imSet.firstOrNull;
          if (genau != null) return genau;
        }
        t = name;
      }
    }
    final k = katalog.zumNamen(t);
    if (k != null) return SpielKatalog.vorzeigedruck(k);
    // Mehrere Karten mit diesem Namen (Pokémon): die neueste
    final mehrere = katalog.jeName[falte(t)];
    if (mehrere == null) return null;
    final drucke = [for (final i in mehrere) SpielKatalog.vorzeigedruck(katalog.spielkarten[i])]
      ..sort((a, b) => a.ordnung.compareTo(b.ordnung));
    return drucke.first;
  }

  /// Eine Zeile in der Schreibweise, die die Seiten des jeweiligen Spiels lesen.
  static String zeile(int n, DruckKarte k) => switch (k.spiel.id) {
        'mtg' => '$n ${k.name} (${k.set.code}) ${k.nr}${k.foil ? ' *F*' : ''}',
        'pkm' => '$n ${k.name} ${k.set.kuerzel.isEmpty ? k.set.code : k.set.kuerzel} ${nummerKurz(k.nr)}',
        'fw' => '${n}x${k.baseId}',
        // Wie Cardmarket seine Karten nennt
        'ff' => '$n ${k.name} (${k.karte.nummer.isEmpty ? k.baseId : k.karte.nummer})',
        _ => '$n ${k.name}',
      };

  /// Schreibt ein Deck so, wie es die Seiten des jeweiligen Spiels wieder einlesen.
  static String schreiben(MeinDeck deck, SpielKatalog katalog) {
    final anfuehrer = [for (final id in [?deck.leaderId, ?deck.partnerId]) ?katalog.karte(id)];
    final karten = [
      for (final e in deck.karten.entries)
        if (katalog.karte(e.key) case final k?) (k: k, n: e.value),
    ]..sort((a, b) => a.k.name.compareTo(b.k.name));
    final magic = katalog.spiel.id == 'mtg';
    return [
      if (anfuehrer.isNotEmpty && magic) 'Commander',
      for (final a in anfuehrer) zeile(1, a),
      if (anfuehrer.isNotEmpty && magic) '\nDeck',
      for (final e in karten) zeile(e.n, e.k),
    ].join('\n');
  }
}

/// Eine Kartenliste (Turnierdeck, Precon), abgeglichen mit Katalog und Sammlung.
class ListenAbgleich {
  /// Gefundene Karten mit Anzahl, in der Reihenfolge der Liste.
  final List<({DruckKarte karte, int anzahl})> karten;
  final List<({DruckKarte karte, int anzahl})> seite;
  final List<DruckKarte> kommandeure;

  /// Namen, die der Katalog nicht kennt.
  final List<ListenKarte> unbekannt;

  const ListenAbgleich({required this.karten, this.seite = const [], this.kommandeure = const [], this.unbekannt = const []});

  factory ListenAbgleich.von(
    SpielKatalog katalog, {
    required List<ListenKarte> karten,
    List<ListenKarte> seite = const [],
    List<String> kommandeure = const [],
  }) {
    final unbekannt = <ListenKarte>[];
    List<({DruckKarte karte, int anzahl})> suche(List<ListenKarte> liste) {
      final aus = <({DruckKarte karte, int anzahl})>[];
      for (final l in liste) {
        final k = druck(katalog, l.karte);
        k == null ? unbekannt.add(l) : aus.add((karte: k, anzahl: l.anzahl));
      }
      return aus;
    }

    return ListenAbgleich(
      karten: suche(karten),
      seite: suche(seite),
      kommandeure: [for (final k in kommandeure) ?druck(katalog, k)],
      unbekannt: unbekannt,
    );
  }

  /// Karte zu einer ID oder einem Namen.
  static DruckKarte? druck(SpielKatalog katalog, String karte) {
    final id = katalog.karte(karte);
    if (id != null) return id;
    final k = katalog.zumNamen(karte);
    return k == null ? null : SpielKatalog.vorzeigedruck(k);
  }

  /// Alles, was zum Spielen gebraucht wird: Hauptdeck und Commander.
  Iterable<({DruckKarte karte, int anzahl})> get hauptdeck sync* {
    for (final k in kommandeure) {
      yield (karte: k, anzahl: 1);
    }
    yield* karten;
  }

  /// Wie viele davon in der Sammlung liegen und welche fehlen (Druck-ID -> Anzahl).
  ({int hat, int braucht, Map<String, int> fehlend}) besitz(int Function(DruckKarte k) besitzVon) {
    final rest = <String, int>{};
    final fehlend = <String, int>{};
    var hat = 0, braucht = 0;
    for (final e in hauptdeck) {
      braucht += e.anzahl;
      final da = rest[e.karte.gruppe] ??= besitzVon(e.karte);
      final nimm = da < e.anzahl ? da : e.anzahl;
      rest[e.karte.gruppe] = da - nimm;
      hat += nimm;
      if (nimm < e.anzahl) fehlend[e.karte.id] = (fehlend[e.karte.id] ?? 0) + e.anzahl - nimm;
    }
    for (final u in unbekannt) {
      braucht += u.anzahl;
    }
    return (hat: hat, braucht: braucht, fehlend: fehlend);
  }

  /// Als Vorlage fuer ein eigenes Deck.
  ({String? leaderId, String? partnerId, Map<String, int> karten}) alsVorlage() {
    final map = <String, int>{};
    final anfuehrer = [for (final k in kommandeure) k.id];
    for (final e in karten) {
      if (e.karte.spiel.id == 'fw' && e.karte.karte.art == 'LEADER') {
        anfuehrer.add(e.karte.id);
      } else {
        map[e.karte.id] = (map[e.karte.id] ?? 0) + e.anzahl;
      }
    }
    return (leaderId: anfuehrer.firstOrNull, partnerId: anfuehrer.length > 1 ? anfuehrer[1] : null, karten: map);
  }
}
