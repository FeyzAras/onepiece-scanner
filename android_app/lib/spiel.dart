import 'package:flutter/material.dart';

/// Name der App, wie er auf dem Handy steht. Das Paket heisst weiter onepiece_scanner - sonst
/// waere es fuer Android eine andere App und kein Update.
const appName = 'TCG Scanner';

/// Eine Seite mit Ranglisten, die die App nur im Browser oeffnet - weil sie automatische
/// Abrufe ablehnt oder keine Schnittstelle anbietet.
class MetaLink {
  final String name;
  final String url;
  final String was;

  const MetaLink(this.name, this.url, this.was);
}

/// Woher die Daten eines Spiels stammen - fuer die Seite "Quellen".
class Datenquelle {
  final String name;
  final String url;
  final String was;

  /// Lizenz, wenn sie eine Nennung verlangt.
  final String? lizenz;

  const Datenquelle(this.name, this.url, this.was, {this.lizenz});
}

/// Ein Sammelkartenspiel und alles, worin es sich von den anderen unterscheidet: Namen,
/// Farben, Kartenarten, Seltenheiten, wo die Kartennummer steht, woher die Daten kommen.
///
/// Die Ansichten fragen nur hier nach und kennen kein bestimmtes Spiel. Welches Spiel gerade
/// offen ist, wird durchgereicht (HomePage -> Ansichten, Karte -> [Spiel]) - bewusst nicht als
/// globale Variable, sonst koennte ein noch laufender Speichervorgang von Magic in der
/// Pokémon-Sammlung landen.
class Spiel {
  /// Kennung in Dateinamen und Speicherschluesseln: op, mtg, pkm, lor, fw, ff. Nie aendern.
  final String id;

  final String name;
  final String kurz;

  /// Eine Zeile fuer die Auswahl beim Start.
  final String untertitel;
  final Color farbe;

  /// Ersatz fuer das Logo, falls es fehlt.
  final IconData zeichen;

  /// Helles Logo, das einen dunklen Grund braucht.
  final bool logoAufDunkel;

  /// Name des Spiels in Cardmarkets Adressen, z.B. "OnePiece".
  final String cardmarket;

  /// Farben: Kennung im Katalog -> Anzeigename, in der ueblichen Reihenfolge.
  final Map<String, String> farbNamen;
  final Map<String, Color> farbWerte;

  /// Wie die Farben in diesem Spiel heissen: "Farbe", bei Pokémon "Typ", bei Lorcana "Tinte".
  final String farbWort;

  /// Wie die Zahl heisst, die im Katalog als Kosten steht. Bei Pokémon sind es die KP.
  final String kostenWort;

  /// Karten ausserhalb des Grundsets, in der Mehrzahl: "Alt-Arts", "Geheime Karten".
  final String extraWort;

  /// Kartenart im Katalog -> Anzeigename, in der ueblichen Reihenfolge.
  final Map<String, String> typNamen;

  /// Seltenheit im Katalog -> Kurzform fuer Listen, haeufigste zuerst.
  final Map<String, String> seltenheiten;

  /// Seltenheit -> ausgeschriebener Name, wo die Kennung allein nichts sagt.
  final Map<String, String> seltenheitNamen;

  /// Seltenheiten, die nichts ueber den Wert sagen (Promos) - in Ranglisten ans Ende.
  final Set<String> seltenheitenHinten;

  /// Name der zweiten Fassung eines Drucks ("Foil", "Reverse Holo"). Null, wenn es keine gibt.
  final String? foilName;

  /// Unterscheidet das Spiel eine Karte von ihren Ausgaben? Bei One Piece und Fusion World
  /// steht auf jedem Nachdruck nur dieselbe Nummer. Magic, Pokémon und Lorcana nummerieren je
  /// Set, Final Fantasy druckt bei Nachdrucken beide Nummern auf.
  final bool vieleAusgaben;

  /// Beispiele fuer Suchfelder und Hilfetexte.
  final String sucheKurz;
  final String sucheHilfe;

  /// Beispiel im Eingabefeld des Imports.
  final String importBeispiel;

  /// Vorsilbe exportierter Dateien.
  final String dateiName;

  /// Ab welchem Preis (Cent) der Datenlauf einen Verlauf schreibt. Darunter gibt es keine Kurve.
  final int verlaufAbCent;

  /// Was beim Scannen scharf im Bild sein muss.
  final String scanHinweis;

  /// Wo auf der Karte Nummer und Name stehen, als Anteile der Kartenflaeche.
  final List<Rect> scanFelder;

  final List<MetaLink> metaLinks;
  final List<Datenquelle> quellen;

  const Spiel._({
    required this.id,
    required this.name,
    required this.kurz,
    required this.untertitel,
    required this.farbe,
    required this.zeichen,
    this.logoAufDunkel = false,
    required this.cardmarket,
    required this.farbNamen,
    required this.farbWerte,
    this.farbWort = 'Farbe',
    this.kostenWort = 'Kosten',
    required this.extraWort,
    required this.typNamen,
    required this.seltenheiten,
    this.seltenheitNamen = const {},
    this.seltenheitenHinten = const {},
    this.foilName,
    this.vieleAusgaben = false,
    required this.sucheKurz,
    required this.sucheHilfe,
    required this.importBeispiel,
    required this.dateiName,
    this.verlaufAbCent = 0,
    required this.scanHinweis,
    required this.scanFelder,
    this.metaLinks = const [],
    this.quellen = const [],
  });

  bool get istOnePiece => id == 'op';

  /// Was ein Master-Set ueber das normale Set hinaus enthaelt, fuer mitten im Satz:
  /// "weitere Motive und Foil", "Alt-Arts".
  String get masterZusatz => [
        extraWort.replaceFirstMapped(RegExp(r'^\w+e (?=[A-Z])'), (m) => m[0]!.toLowerCase()),
        ?foilName,
      ].join(' und ');

  /// Logo des Spiels, freigestellt.
  String get logo => 'assets/logos/$id.png';

  /// Anhang an Speicherschluessel und Ordnernamen. Leer bei One Piece: Dessen Sammlung liegt
  /// seit der ersten Version unter dem Schluessel ohne Anhang und bleibt dort.
  String get bereich => istOnePiece ? '' : '_$id';

  /// Farblos wird im Katalog durch eine leere Farbliste ausgedrueckt, im Filter durch "-".
  static const farblos = '-';

  String farbName(String farbe) => farbNamen[farbe] ?? farbe;
  String typName(String typ) => typNamen[typ.toUpperCase()] ?? typ;
  String seltenheitKurz(String s) => seltenheiten[s] ?? s;
  String seltenheitName(String s) => seltenheitNamen[s] ?? s;

  /// Seltenheit fuer Filter: ausgeschrieben, bei One Piece und Fusion World das gewohnte Kuerzel.
  String seltenheitImFilter(String s) => vieleAusgaben ? seltenheitName(s) : seltenheitKurz(s);

  /// Platz beim Sortieren nach Seltenheit, seltenste zuerst.
  int seltenheitsRang(String s) {
    if (seltenheitenHinten.contains(s)) return 1000;
    final i = seltenheiten.keys.toList().indexOf(s);
    return i < 0 ? 999 : seltenheiten.length - i;
  }

  static const _dim = Color(0xFF9AA1AC);

  static const onePiece = Spiel._(
    id: 'op',
    name: 'One Piece Card Game',
    kurz: 'One Piece',
    untertitel: 'Leader, Decks aus dem aktuellen Set, Tierlists',
    farbe: Color(0xFFE0383D),
    zeichen: Icons.sailing,
    cardmarket: 'OnePiece',
    farbNamen: {
      'Red': 'Rot',
      'Green': 'Grün',
      'Blue': 'Blau',
      'Purple': 'Lila',
      'Black': 'Schwarz',
      'Yellow': 'Gelb',
    },
    farbWerte: {
      'Red': Color(0xFFE0383D),
      'Green': Color(0xFF2FA36B),
      'Blue': Color(0xFF3B82F6),
      'Purple': Color(0xFF9B5DE5),
      'Black': Color(0xFF6B7280),
      'Yellow': Color(0xFFFFC53D),
    },
    extraWort: 'Alt-Arts',
    typNamen: {'LEADER': 'Leader', 'CHARACTER': 'Charakter', 'EVENT': 'Event', 'STAGE': 'Stage'},
    seltenheiten: {
      'C': 'C',
      'UC': 'UC',
      'R': 'R',
      'SR': 'SR',
      'SEC': 'SEC',
      'L': 'L',
      'SP CARD': 'SP',
      'TR': 'TR',
      'P': 'P',
    },
    seltenheitNamen: {
      'C': 'Common',
      'UC': 'Uncommon',
      'R': 'Rare',
      'SR': 'Super Rare',
      'SEC': 'Secret Rare',
      'L': 'Leader',
      'SP CARD': 'Special Card',
      'TR': 'Treasure Rare',
      'P': 'Promo',
    },
    sucheKurz: 'Name, Nummer oder Set – z. B. „newgate sp"',
    sucheHilfe: 'Suche nach Name („Edward Newgate"), Nummer („OP17-040") oder Set („OP18"). '
        'Mehrere Wörter grenzen ein: „newgate sp", „zoro parallele". '
        'Jedes Motiv steht mit Bild da – tippe auf das, das deine Karte zeigt.',
    importBeispiel: '4xOP01-001\n2xST01-002\nOP09-004\n…',
    dateiName: 'onepiece',
    scanHinweis: 'Kartennummer unten rechts ins Bild halten',
    scanFelder: [Rect.fromLTWH(0.58, 0.915, 0.36, 0.055)],
    quellen: [
      Datenquelle('Bandai', 'https://en.onepiece-cardgame.com/cardlist/', 'Karten und Bilder'),
      Datenquelle('Cardmarket', 'https://www.cardmarket.com/de/OnePiece', 'Preise'),
      Datenquelle('Limitless', 'https://play.limitlesstcg.com', 'Turnierergebnisse'),
      Datenquelle('onepiecetopdecks.com', 'https://onepiecetopdecks.com', 'Decklisten'),
    ],
  );

  static const magic = Spiel._(
    id: 'mtg',
    name: 'Magic: The Gathering',
    kurz: 'Magic',
    untertitel: 'Commander, Precons und Ranglisten je Format',
    farbe: Color(0xFF2FA37C),
    zeichen: Icons.auto_fix_high,
    cardmarket: 'Magic',
    farbNamen: {'W': 'Weiß', 'U': 'Blau', 'B': 'Schwarz', 'R': 'Rot', 'G': 'Grün', farblos: 'Farblos'},
    farbWerte: {
      'W': Color(0xFFEFE3B8),
      'U': Color(0xFF3B82F6),
      'B': Color(0xFF6B7280),
      'R': Color(0xFFE0383D),
      'G': Color(0xFF2FA36B),
      farblos: _dim,
    },
    kostenWort: 'Manawert',
    extraWort: 'Weitere Motive',
    typNamen: {
      'CREATURE': 'Kreatur',
      'PLANESWALKER': 'Planeswalker',
      'INSTANT': 'Spontanzauber',
      'SORCERY': 'Hexerei',
      'ENCHANTMENT': 'Verzauberung',
      'ARTIFACT': 'Artefakt',
      'BATTLE': 'Schlacht',
      'LAND': 'Land',
      'OTHER': 'Sonstige',
    },
    seltenheiten: {'C': 'C', 'U': 'U', 'R': 'R', 'B': 'B', 'S': 'S', 'M': 'M'},
    seltenheitNamen: {
      'C': 'Common',
      'U': 'Uncommon',
      'R': 'Rare',
      'M': 'Mythic Rare',
      'S': 'Special',
      'B': 'Bonus',
    },
    foilName: 'Foil',
    vieleAusgaben: true,
    sucheKurz: 'Name, Set oder Nummer – z. B. „sol ring cmm"',
    sucheHilfe: 'Suche nach Name (englisch oder deutsch), Set („NEO" oder „Kamigawa") und Nummer. '
        'Mehrere Wörter grenzen ein: „sol ring cmm", „neo 266". '
        'Danach wählst du die Ausgabe, die du in der Hand hast.',
    importBeispiel: '4 Lightning Bolt\n1 Sol Ring (CMM) 396\n1x Zauberspiegel\n…',
    dateiName: 'magic',
    verlaufAbCent: 50,
    scanHinweis: 'Name oben und die kleine Zeile unten links scharf ins Bild halten',
    scanFelder: [Rect.fromLTWH(0.05, 0.035, 0.68, 0.065), Rect.fromLTWH(0.04, 0.925, 0.40, 0.055)],
    metaLinks: [
      MetaLink('EDHREC', 'https://edhrec.com/commanders', 'Meistgespielte Commander und Kartenvorschläge'),
      MetaLink('Playgroup.gg – Precons', 'https://playgroup.gg/commander/precons', 'Rangliste der Precon-Decks nach Siegquote'),
      MetaLink('MTGGoldfish', 'https://www.mtggoldfish.com/metagame/standard', 'Metagame aller Formate mit Deckpreisen'),
      MetaLink('EDHTop16', 'https://edhtop16.com', 'Turnierergebnisse im Competitive Commander'),
      MetaLink('MTGTop8', 'https://mtgtop8.com', 'Turnierdecks aller Formate'),
    ],
    quellen: [
      Datenquelle('Scryfall', 'https://scryfall.com', 'Karten und Bilder'),
      Datenquelle('MTGJSON', 'https://mtgjson.com', 'Deutsche Namen und Precon-Decks', lizenz: 'MIT'),
      Datenquelle('Cardmarket', 'https://www.cardmarket.com/de/Magic', 'Preise'),
      Datenquelle('Playgroup.gg', 'https://playgroup.gg/commanders', 'Siegquoten der Commander', lizenz: 'CC BY 4.0'),
      Datenquelle('MTGTop8', 'https://mtgtop8.com', 'Turnieranteile und Decklisten'),
    ],
  );

  static const pokemon = Spiel._(
    id: 'pkm',
    name: 'Pokémon Sammelkartenspiel',
    kurz: 'Pokémon',
    untertitel: 'Alle Sets seit 1999, Ranglisten für Standard und Expanded',
    farbe: Color(0xFF3B82F6),
    zeichen: Icons.bolt,
    cardmarket: 'Pokemon',
    farbWort: 'Typ',
    farbNamen: {
      'G': 'Pflanze',
      'R': 'Feuer',
      'W': 'Wasser',
      'L': 'Elektro',
      'P': 'Psycho',
      'F': 'Kampf',
      'D': 'Finsternis',
      'M': 'Metall',
      'Y': 'Fee',
      'N': 'Drache',
      'C': 'Farblos',
    },
    farbWerte: {
      'G': Color(0xFF2FA36B),
      'R': Color(0xFFE8623A),
      'W': Color(0xFF3B82F6),
      'L': Color(0xFFFFC53D),
      'P': Color(0xFF9B5DE5),
      'F': Color(0xFFB4693A),
      'D': Color(0xFF4B5563),
      'M': Color(0xFF8FA3B5),
      'Y': Color(0xFFE88BB8),
      'N': Color(0xFFA08A3C),
      'C': Color(0xFFD1D5DB),
    },
    kostenWort: 'KP',
    extraWort: 'Geheime Karten',
    typNamen: {
      'POKEMON': 'Pokémon',
      'SUPPORTER': 'Unterstützer',
      'ITEM': 'Item',
      'TOOL': 'Ausrüstung',
      'STADIUM': 'Stadion',
      'TRAINER': 'Trainer',
      'ENERGY': 'Energie',
    },
    seltenheiten: {
      'Common': 'C',
      'Uncommon': 'U',
      'Rare': 'R',
      'Holo Rare': 'Holo',
      'Rare Holo': 'Holo',
      'Classic Collection': 'CLC',
      'Rare Holo LV.X': 'LV.X',
      'Rare PRIME': 'Prime',
      'LEGEND': 'LEGEND',
      'Holo Rare V': 'V',
      'Holo Rare VMAX': 'VMAX',
      'Holo Rare VSTAR': 'VSTAR',
      'Double rare': 'RR',
      'ACE SPEC Rare': 'ACE',
      'Amazing Rare': 'AR',
      'Radiant Rare': 'Radiant',
      'Futuristic Rare': 'FUT',
      'Pikachu Rare': 'PIKA',
      'RGB Rare': 'RGB',
      'Mega Attack Rare': 'MAR',
      'Illustration rare': 'IR',
      'Full Art Trainer': 'FA',
      'Ultra Rare': 'UR',
      'Shiny rare': 'S',
      'Shiny rare V': 'SV',
      'Shiny rare VMAX': 'SVM',
      'Shiny Ultra Rare': 'SSR',
      'Secret Rare': 'SEC',
      'Hyper rare': 'HR',
      'Black White Rare': 'BWR',
      'Special illustration rare': 'SIR',
      'Mega Hyper Rare': 'MHR',
      'Promo': 'Promo',
    },
    seltenheitenHinten: {'Promo', ''},
    foilName: 'Reverse Holo',
    vieleAusgaben: true,
    sucheKurz: 'Name, Set oder Nummer – z. B. „glurak 151"',
    sucheHilfe: 'Suche nach Name (englisch oder deutsch), Set („SVI" oder „Karmesin") und Nummer. '
        'Mehrere Wörter grenzen ein: „glurak 199", „pikachu promo". '
        'Danach wählst du die Ausgabe, die du in der Hand hast.',
    importBeispiel: '4 Charizard ex OBF 125\n2 Pikachu SVI 63\n1 Glurak\n…',
    dateiName: 'pokemon',
    verlaufAbCent: 20,
    scanHinweis: 'Nummer unten auf der Karte ins Bild halten, z. B. 080/198',
    scanFelder: [Rect.fromLTWH(0.05, 0.035, 0.60, 0.065), Rect.fromLTWH(0.04, 0.925, 0.44, 0.055)],
    metaLinks: [
      MetaLink('Limitless – Decks', 'https://limitlesstcg.com/decks', 'Metagame der offiziellen Turniere'),
      MetaLink('Limitless Online', 'https://play.limitlesstcg.com/decks?game=PTCG', 'Metagame der Online-Turniere'),
      MetaLink('pokemon.com', 'https://www.pokemon.com/de/pokemon-sammelkartenspiel/', 'Offizielle Seite mit Formaten und Regeln'),
    ],
    quellen: [
      Datenquelle('TCGdex', 'https://tcgdex.dev', 'Karten, deutsche Namen und Bilder', lizenz: 'MIT'),
      Datenquelle('Cardmarket', 'https://www.cardmarket.com/de/Pokemon', 'Preise'),
      Datenquelle('Limitless', 'https://play.limitlesstcg.com', 'Turnierergebnisse und Decklisten'),
    ],
  );

  static const lorcana = Spiel._(
    id: 'lor',
    name: 'Disney Lorcana',
    kurz: 'Lorcana',
    untertitel: 'Alle Kapitel, Tinten, Turnierdecks',
    farbe: Color(0xFF9B5DE5),
    zeichen: Icons.auto_awesome,
    cardmarket: 'Lorcana',
    farbWort: 'Tinte',
    farbNamen: {'A': 'Bernstein', 'Y': 'Amethyst', 'E': 'Smaragd', 'R': 'Rubin', 'S': 'Saphir', 'T': 'Stahl'},
    farbWerte: {
      'A': Color(0xFFF2A93B),
      'Y': Color(0xFF9B5DE5),
      'E': Color(0xFF2FA36B),
      'R': Color(0xFFD9304F),
      'S': Color(0xFF3B82F6),
      'T': Color(0xFF9CA3AF),
    },
    extraWort: 'Sonderkarten',
    typNamen: {
      'CHARACTER': 'Charakter',
      'ACTION': 'Aktion',
      'SONG': 'Lied',
      'ITEM': 'Gegenstand',
      'LOCATION': 'Ort',
    },
    seltenheiten: {
      'Common': 'C',
      'Uncommon': 'U',
      'Rare': 'R',
      'Super Rare': 'SR',
      'Legendary': 'L',
      'Epic': 'Epic',
      'Enchanted': 'Ench.',
      'Iconic': 'Iconic',
      'Special': 'Promo',
    },
    seltenheitenHinten: {'Special'},
    foilName: 'Foil',
    vieleAusgaben: true,
    sucheKurz: 'Name, Set oder Nummer – z. B. „elsa s1"',
    sucheHilfe: 'Suche nach Name (englisch oder deutsch), Set („S1" oder „First Chapter") und Nummer. '
        'Mehrere Wörter grenzen ein: „elsa s1", „ariel enchanted". '
        'Danach wählst du die Ausgabe, die du in der Hand hast.',
    importBeispiel: '4 Elsa - Snow Queen\n2 Be Prepared\n…',
    dateiName: 'lorcana',
    scanHinweis: 'Nummer unten links ins Bild halten, z. B. 102/204 · EN · 7',
    scanFelder: [Rect.fromLTWH(0.05, 0.545, 0.72, 0.085), Rect.fromLTWH(0.04, 0.935, 0.40, 0.045)],
    metaLinks: [
      MetaLink('inkDecks', 'https://inkdecks.com/lorcana-metagame', 'Metagame und Turnierdecks'),
      MetaLink('Lorcana.gg', 'https://lorcana.gg/tier-list', 'Tierlist'),
      MetaLink('Geeky Domain', 'https://geekydomain.com/blogs/guides/lorcana-archetype-tier-list', 'Tierlist nach Archetyp'),
      MetaLink('Spellmana', 'https://spellmana.com/lorcana-meta-tier-list', 'Tierlist'),
      MetaLink('Limitless Online', 'https://play.limitlesstcg.com/decks?game=LORCANA', 'Ergebnisse der Online-Turniere'),
    ],
    quellen: [
      Datenquelle('LorcanaJSON', 'https://lorcanajson.org', 'Karten und deutsche Namen', lizenz: 'MIT'),
      Datenquelle('Ravensburger', 'https://www.disneylorcana.com', 'Bilder'),
      Datenquelle('Cardmarket', 'https://www.cardmarket.com/de/Lorcana', 'Preise'),
      Datenquelle('Limitless', 'https://play.limitlesstcg.com', 'Turnierergebnisse und Decklisten'),
    ],
  );

  static const fusionWorld = Spiel._(
    id: 'fw',
    name: 'Dragon Ball Super Fusion World',
    kurz: 'Dragon Ball',
    untertitel: 'Fusion World: alle Sets, Leader und Parallelen',
    farbe: Color(0xFFF97316),
    zeichen: Icons.local_fire_department,
    logoAufDunkel: true,
    cardmarket: 'DragonBallSuper',
    farbNamen: {'R': 'Rot', 'U': 'Blau', 'G': 'Grün', 'Y': 'Gelb', 'B': 'Schwarz'},
    farbWerte: {
      'R': Color(0xFFE0383D),
      'U': Color(0xFF3B82F6),
      'G': Color(0xFF2FA36B),
      'Y': Color(0xFFFFC53D),
      'B': Color(0xFF6B7280),
    },
    extraWort: 'Parallelen',
    typNamen: {'LEADER': 'Leader', 'BATTLE': 'Battle', 'EXTRA': 'Extra', 'ENERGY MARKER': 'Energie-Marker'},
    seltenheiten: {'C': 'C', 'UC': 'UC', 'R': 'R', 'SR': 'SR', 'L': 'L', 'SCR': 'SCR', 'PR': 'PR', 'None': '–'},
    seltenheitNamen: {
      'C': 'Common',
      'UC': 'Uncommon',
      'R': 'Rare',
      'SR': 'Super Rare',
      'L': 'Leader',
      'SCR': 'Secret Rare',
      'PR': 'Promo',
      'None': 'ohne Seltenheit',
    },
    seltenheitenHinten: {'PR', 'None'},
    sucheKurz: 'Name, Nummer oder Set – z. B. „goku fb01"',
    sucheHilfe: 'Suche nach Name („Son Goku"), Nummer („FB01-001") oder Set („FB05"). '
        'Mehrere Wörter grenzen ein: „goku fb01", „vegeta leader". '
        'Jedes Motiv steht mit Bild da – tippe auf das, das deine Karte zeigt.',
    importBeispiel: '4xFB01-001\n2xFS01-05\n…',
    dateiName: 'dragonball',
    scanHinweis: 'Kartennummer unten rechts ins Bild halten, z. B. FB01-001',
    scanFelder: [Rect.fromLTWH(0.58, 0.915, 0.36, 0.055)],
    metaLinks: [
      MetaLink('Geeky Domain', 'https://geekydomain.com/blogs/guides/fusion-world-meta-tier-list', 'Tierlist der Leader'),
      MetaLink('Spellmana', 'https://spellmana.com/dragon-ball-super-fusion-meta-tier-list/', 'Tierlist'),
      MetaLink('dragonball.gg', 'https://dragonball.gg', 'Decks und Karten'),
      MetaLink('Limitless Online', 'https://play.limitlesstcg.com/tournaments?game=FW', 'Ergebnisse der Online-Turniere'),
      MetaLink('Bandai', 'https://www.dbs-cardgame.com/fw/en/', 'Offizielle Seite mit Turnieren'),
    ],
    quellen: [
      Datenquelle('TCGCSV', 'https://tcgcsv.com', 'Karten und Bilder (TCGplayer)'),
      Datenquelle('Cardmarket', 'https://www.cardmarket.com/de/DragonBallSuper', 'Preise'),
    ],
  );

  static const finalFantasy = Spiel._(
    id: 'ff',
    name: 'Final Fantasy Trading Card Game',
    kurz: 'Final Fantasy',
    untertitel: 'Alle Opus-Sets, Full Arts, Promos',
    farbe: Color(0xFF5B8DEF),
    zeichen: Icons.diamond_outlined,
    cardmarket: 'FinalFantasy',
    farbWort: 'Element',
    farbNamen: {
      'F': 'Feuer',
      'I': 'Eis',
      'W': 'Wind',
      'E': 'Erde',
      'L': 'Blitz',
      'A': 'Wasser',
      'H': 'Licht',
      'D': 'Dunkelheit',
    },
    farbWerte: {
      'F': Color(0xFFE0383D),
      'I': Color(0xFF8FD6F2),
      'W': Color(0xFF2FA36B),
      'E': Color(0xFFD9A441),
      'L': Color(0xFF9B5DE5),
      'A': Color(0xFF3B82F6),
      'H': Color(0xFFEFE3B8),
      'D': Color(0xFF6B7280),
    },
    extraWort: 'Full Arts',
    typNamen: {
      'FORWARD': 'Stürmer',
      'BACKUP': 'Unterstützer',
      'SUMMON': 'Beschwörung',
      'MONSTER': 'Monster',
      'MARKER': 'Marker',
    },
    seltenheiten: {'Starter': 'S', 'Common': 'C', 'Rare': 'R', 'Hero': 'H', 'Legend': 'L', 'Promo': 'PR', 'None': '–'},
    seltenheitNamen: {'None': 'ohne Seltenheit'},
    seltenheitenHinten: {'Promo', 'None'},
    foilName: 'Foil',
    vieleAusgaben: true,
    sucheKurz: 'Name, Nummer oder Set – z. B. „cloud 1-182"',
    sucheHilfe: 'Suche nach Name („Cloud"), Nummer („1-182") oder Set („Opus I"). '
        'Mehrere Wörter grenzen ein: „cloud legend", „auron full art". '
        'Danach wählst du die Ausgabe, die du in der Hand hast.',
    importBeispiel: '3 Cloud (1-182L)\n2 Auron (30-001)\n16-099C\n…',
    dateiName: 'finalfantasy',
    scanHinweis: 'Die kleine Nummer unten in der Mitte scharf ins Bild halten, z. B. 30-076L',
    scanFelder: [Rect.fromLTWH(0.18, 0.035, 0.75, 0.07), Rect.fromLTWH(0.38, 0.94, 0.26, 0.035)],
    metaLinks: [
      MetaLink('FFDecks', 'https://ffdecks.com', 'Decks der Community'),
      MetaLink('Materia Hunter', 'https://materiahunter.com', 'Turnierdecks und Kartensuche'),
      MetaLink('Square Enix', 'https://fftcg.square-enix-games.com/en', 'Offizielle Seite mit Regeln und Turnieren'),
      MetaLink('Sperrliste', 'https://fftcg.square-enix-games.com/en/play-article/ban-list-errata', 'Gesperrte Karten je Format'),
    ],
    quellen: [
      Datenquelle('TCGCSV', 'https://tcgcsv.com', 'Karten und Bilder (TCGplayer)'),
      Datenquelle('Cardmarket', 'https://www.cardmarket.com/de/FinalFantasy', 'Preise'),
    ],
  );

  /// Reihenfolge wie in der Auswahl beim Start.
  static const alle = [onePiece, magic, pokemon, lorcana, fusionWorld, finalFantasy];

  /// Das Spiel zu einer Kennung, oder null.
  static Spiel? finde(String? id) {
    for (final s in alle) {
      if (s.id == id) return s;
    }
    return null;
  }
}
