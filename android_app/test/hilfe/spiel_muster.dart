import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:onepiece_scanner/druck_karte.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_daten.dart';

/// Kleine Kataloge im Format von scripts/spiele/lauf.js - gerade genug fuer Erkennung, Regeln
/// und Ansichten.
///
/// gruppen: [name, nameDe|0, typ, farben, identitaet, kosten, formatBits, merkmale, max, nummer, power]
/// karten:  [nr, gruppe, seltenheit, bild, fassungen, idProduct, idFoil, cmPfad, bildKlein, motiv]
const _alle = 0x1FF; // alle Magic-Formate ausser "in Vintage beschraenkt"
const _ohneStandard = _alle & ~1;
const _nurCommander = 1 << 6 | 1 << 8;

final Map<String, Map<String, Object>> musterKataloge = {
  'mtg': {
    'v': 1,
    'spiel': 'mtg',
    'bild': 'https://cards.scryfall.io/normal/front/{1}/{2}/{x}.jpg',
    'klein': 'https://cards.scryfall.io/small/front/{1}/{2}/{x}.jpg',
    'sets': [
      ['NEO', 'Kamigawa: Neon Dynasty', '2022-02-18', 302, 0, 4900],
      ['CMM', 'Commander Masters', '2023-08-04', 436, 0, 5400],
      ['LEA', 'Limited Edition Alpha', '1993-08-05', 0, 0, 1],
    ],
    'typen': [
      ['Legendary Creature — Human Artificer', 'CREATURE'],
      ['Instant', 'INSTANT'],
      ['Artifact', 'ARTIFACT'],
      ['Basic Land — Mountain', 'LAND'],
      ['Legendary Land', 'LAND'],
      ['Creature — Goblin', 'CREATURE'],
    ],
    'gruppen': [
      ['Krenko, Mob Boss', 'Krenko, Bandenchef', 0, 'R', 0, 4, _ohneStandard, 1],
      ['Lightning Bolt', 'Blitzschlag', 1, 'R', 0, 1, _ohneStandard & ~2],
      ['Sol Ring', 0, 2, '', '-', 1, _nurCommander | 1 << 4 | 1 << 9],
      ['Mountain', 'Gebirge', 3, '', 'R', 0, _alle, 16, 99],
      ['Boseiju, Who Endures', 'Boseiju, die Überdauernde', 4, '', 'G', 0, _alle],
      ['Goblin Guide', 0, 5, 'R', 0, 1, _ohneStandard],
      ['Counterspell', 'Gegenzauber', 1, 'U', 0, 2, _ohneStandard & ~2],
      ['Tymna the Weaver', 0, 0, 'WB', 0, 3, _ohneStandard, 3],
      ['Thrasios, Triton Hero', 0, 0, 'UG', 0, 2, _ohneStandard, 3],
      ['Fire // Ice', 0, 1, 'UR', 0, 2, _ohneStandard],
      ['Cyclonic Rift', 0, 1, 'U', 0, 2, _ohneStandard, 8],
    ],
    'karten': {
      'NEO': [
        ['266', 4, 'R', 'a1b2-neo266', 3, 600001, 600002],
        ['302', 3, 'C', 'a1b2-neo302', 1, 600003],
        ['412', 4, 'R', 'a1b2-neo412', 2, 600004],
      ],
      'CMM': [
        ['236', 0, 'M', 'c3d4-cmm236', 3, 700001, 700001],
        ['396', 2, 'U', 'c3d4-cmm396', 3, 700002, 700003],
        ['400', 6, 'C', 'c3d4-cmm400', 1, 700004],
        ['401', 7, 'M', 'c3d4-cmm401', 1, 700005],
        ['402', 8, 'M', 'c3d4-cmm402', 1, 700006],
        ['403', 9, 'U', 'c3d4-cmm403', 1, 700007],
        ['404', 5, 'R', 'c3d4-cmm404', 1, 700008],
        ['405', 10, 'R', 'c3d4-cmm405', 1, 700009],
      ],
      'LEA': [
        ['161', 1, 'C', 'e5f6-lea161', 1, 100001],
        ['270', 2, 'U', 'e5f6-lea270', 1, 100002],
        ['295', 3, 'C', 'e5f6-lea295', 1, 100003],
      ],
    },
  },
  'pkm': {
    'v': 1,
    'spiel': 'pkm',
    'bild': 'https://assets.tcgdex.net/en/{x}/high.webp',
    'klein': 'https://assets.tcgdex.net/en/{x}/low.webp',
    'sets': [
      ['SV01', 'Scarlet & Violet', '2023-03-31', 198, 'SVI', 5200],
      ['SWSH4', 'Vivid Voltage', '2020-11-13', 185, 'VIV', 3000],
      ['BASE1', 'Base Set', '1999-01-09', 102, 0, 1500],
    ],
    'typen': [
      ['Basis', 'POKEMON'],
      ['Phase 1', 'POKEMON'],
      ['Item', 'ITEM'],
      ['Basis-Energie', 'ENERGY'],
      ['Item', 'ITEM'],
    ],
    'gruppen': [
      ['Pikachu', 0, 0, 'L', 0, 60, 3, 1],
      ['Charizard', 'Glurak', 1, 'R', 0, 120, 2],
      ['Rare Candy', 'Sonderbonbon', 2, '', 0, 0, 3],
      ['Lightning Energy', 'Elektro-Energie', 3, 'L', 0, 0, 3, 2, 99],
      ['Prime Catcher', 0, 4, '', 0, 0, 3, 4],
      ['Pikachu', 0, 0, 'L', 0, 70, 2, 1],
    ],
    'karten': {
      'SV01': [
        ['063', 0, 'Common', 'sv/sv01/063', 3, 800001, 800002],
        ['191', 2, 'Uncommon', 'sv/sv01/191', 1, 800003],
        ['199', 4, 'ACE SPEC Rare', 'sv/sv01/199', 2, 800004],
        ['257', 3, 'Common', 'sv/sv01/257', 1, 800005],
      ],
      'SWSH4': [
        ['025', 1, 'Rare', 'swsh/swsh4/025', 1, 300001],
        ['043', 5, 'Common', 'swsh/swsh4/043', 1, 300002],
      ],
      'BASE1': [
        ['4', 1, 'Rare', 'base/base1/4', 2, 150001],
      ],
    },
  },
  'lor': {
    'v': 1,
    'spiel': 'lor',
    'bild': 'https://api.lorcana.ravensburger.com/images/en/{x}.jpg',
    'klein': 'https://api.lorcana.ravensburger.com/images/en/{x}_small.jpg',
    'sets': [
      ['S2', 'Rise of the Floodborn', '2023-11-17', 204, 0, 5500],
      ['S1', 'The First Chapter', '2023-08-18', 204, 0, 5400],
    ],
    'typen': [
      ['Storyborn • Hero • Queen', 'CHARACTER'],
      ['Action • Song', 'SONG'],
    ],
    'gruppen': [
      ['Elsa - Snow Queen', 'Elsa - Schneekönigin', 0, 'Y', 0, 4, 3],
      ['Be Prepared', 'Seid bereit', 1, 'R', 0, 7, 3],
      ['Ariel - On Human Legs', 'Arielle - Auf menschlichen Beinen', 0, 'A', 0, 4, 2],
      ['Mickey Mouse - Brave Little Tailor', 0, 0, 'R', 0, 8, 3],
    ],
    'karten': {
      'S2': [
        ['42', 3, 'Legendary', 's2/42', 3, 850001],
      ],
      'S1': [
        ['1', 2, 'Uncommon', 's1/1', 3, 840001, 0, 'The-First-Chapter/Ariel-On-Human-Legs-V1'],
        ['42', 0, 'Uncommon', 's1/42', 3, 840002],
        ['128', 1, 'Rare', 's1/128', 3, 840003],
        ['207', 0, 'Enchanted', 's1/207', 2, 840004],
      ],
    },
  },
  'fw': {
    'v': 1,
    'spiel': 'fw',
    'bild': 'https://tcgplayer-cdn.tcgplayer.com/product/{x}_in_1000x1000.jpg',
    'klein': 'https://tcgplayer-cdn.tcgplayer.com/product/{x}_200w.jpg',
    'sets': [
      ['FB01', 'Awakened Pulse', '2024-02-16', 0, 0, 5700],
    ],
    'typen': [
      ['Leader', 'LEADER'],
      ['Battle', 'BATTLE'],
      ['Energy Marker', 'ENERGY MARKER'],
    ],
    'gruppen': [
      ['Son Goku', 0, 0, 'R', 0, 0, 0, 0, 0, 'FB01-001', 15000],
      ['Vegeta', 0, 1, 'R', 0, 2, 0, 0, 0, 'FB01-010', 20000],
      ['Frieza', 0, 1, 'Y', 0, 5, 0, 0, 0, 'FB01-020', 25000],
      ['Energy Marker', 0, 2, '', 0, 0, 0, 0, 0, 'E-01', 0],
    ],
    'karten': {
      'FB01': [
        ['001', 0, 'L', '900001', 1, 760001],
        ['001-ALT', 0, 'L', '900002', 2, 760002, 0, 0, 0, 'Alternate Art'],
        ['010', 1, 'SR', '900003', 1, 760003],
        ['020', 2, 'C', '900004', 1, 760004],
      ],
    },
  },
  'ff': {
    'v': 1,
    'spiel': 'ff',
    'bild': 'https://tcgplayer-cdn.tcgplayer.com/product/{x}_in_1000x1000.jpg',
    'klein': 'https://tcgplayer-cdn.tcgplayer.com/product/{x}_200w.jpg',
    'sets': [
      ['30', 'Memories of Life', '2026-11-13', 0],
      ['RE', 'Legacy Collection', '2025-02-28', 0],
      ['22', 'Hidden Hope', '2024-03-22', 0],
      ['16', 'Emissaries of Light', '2022-03-25', 0],
      ['1', 'Opus I', '2016-10-28', 0],
      ['C', 'Kristall-Marker', '2016-10-24', 0],
    ],
    'typen': [
      ['Forward · SOLDIER · VII', 'FORWARD'],
      ['Backup · Guardian · X', 'BACKUP'],
      ['Summon', 'SUMMON'],
      ['Marker', 'MARKER'],
    ],
    'gruppen': [
      ['Auron', 0, 1, 'F', 0, 4, 0, 0, 0, '30-001', 0],
      ['Tifa', 0, 0, 'E', 0, 3, 0, 0, 0, '16-099', 7000],
      ['Cloud', 0, 0, 'F', 0, 6, 0, 0, 0, '1-182', 9000],
      ['Cloud', 0, 0, 'L', 0, 2, 0, 2, 0, '22-120', 5000],
      ['Ifrit (XVI)', 0, 2, 'F', 0, 5, 0, 1, 0, '30-010', 0],
      ['Crystal Token (Fire)', 0, 3, 'F', 0, 0, 0, 0, 0, 'C-001', 0],
    ],
    'karten': {
      '30': [
        ['001', 0, 'Hero', '950001', 3, 923051],
        ['001-ALT', 0, 'Hero', '950002', 3, 923052, 0, 0, 0, 'Full Art'],
        ['010', 4, 'Rare', '950003', 3, 923060],
      ],
      'RE': [
        ['137', 1, 'Common', '950010', 3, 816500],
      ],
      '22': [
        ['120', 3, 'Hero', '950020', 2, 761800],
      ],
      '16': [
        ['099', 1, 'Common', '950030', 3, 651500],
      ],
      '1': [
        ['182', 2, 'Legend', '950040', 3, 302400],
      ],
      'C': [
        ['001', 5, 'Common', '950050', 3],
      ],
    },
  },
};

final Map<String, Map<String, double>> musterPreise = {
  'mtg': {
    'NEO-266': 30.0, 'NEO-266-FOIL': 42.5, 'NEO-302': 0.1, 'NEO-412': 60.0,
    'CMM-236': 3.0, 'CMM-396': 1.5, 'CMM-396-FOIL': 4.0, 'CMM-400': 1.0,
    'LEA-161': 900.0, 'LEA-270': 2500.0, 'LEA-295': 300.0, 'CMM-404': 5.0,
  },
  'pkm': {'SV01-063': 0.1, 'SV01-063-FOIL': 0.5, 'BASE1-4': 350.0, 'SV01-191': 0.2},
  'lor': {'S1-42': 0.5, 'S1-42-FOIL': 3.0, 'S1-128': 4.0, 'S1-207': 800.0},
  'fw': {'FB01-001': 1.0, 'FB01-001-ALT': 45.0, 'FB01-010': 12.0},
  'ff': {'30-001': 0.6, '30-001-FOIL': 1.7, '30-001-ALT': 20.0, '30-001-ALT-FOIL': 33.0, 'RE-137': 0.2, '1-182': 14.0},
};

Map<String, Object> musterMeta(String spiel) => switch (spiel) {
      'mtg' => {
          'stand': '2026-12-26',
          'quellen': [
            {'id': 'playgroup', 'name': 'Playgroup.gg', 'url': 'https://playgroup.gg/commanders', 'lizenz': 'CC BY 4.0'},
            {'id': 'top8', 'name': 'MTGTop8', 'url': 'https://mtgtop8.com'},
          ],
          'formate': [
            {
              'id': 'CMD', 'name': 'Commander', 'quelle': 'playgroup', 'art': 'commander', 'zeit': 'alle', 'zeitName': 'Alle Partien',
              'bis': '2026-12-26', 'zahl': 20000, 'mittel': 0.25, 'minPartien': 100, 'kommandeur': true,
              'url': 'https://playgroup.gg/commanders',
              'liste': [
                {'n': 'Tymna the Weaver', 'st': 'S', 'w': 0.31, 's': 310, 'v': 690, 'z': 1000, 'u': 'https://playgroup.gg/commander/tymna'},
                {'n': 'Krenko, Mob Boss', 'st': 'A', 'w': 0.28, 's': 2800, 'v': 7200, 'z': 10000, 'u': 'https://playgroup.gg/commander/krenko'},
                {'n': 'Thrasios, Triton Hero', 'st': 'C', 'w': 0.24, 's': 48, 'v': 152, 'z': 200, 'u': 'https://playgroup.gg/commander/thrasios'},
              ],
            },
            {
              'id': 'MO', 'name': 'Modern', 'quelle': 'top8', 'art': 'anteil', 'zeit': '2m', 'zeitName': 'Letzte 2 Monate',
              'bis': '2026-12-26', 'zahl': 2747, 'url': 'https://mtgtop8.com/format?f=MO',
              'liste': [
                {'r': 'MO|1', 'n': 'Red Deck Wins', 'st': 'S', 'a': 0.14, 'g': 'AGGRO', 'u': 'https://mtgtop8.com/archetype?a=1'},
                {'r': 'MO|2', 'n': 'Counterspell Control', 'st': 'B', 'a': 0.03, 'g': 'CONTROL', 'u': 'https://mtgtop8.com/archetype?a=2'},
              ],
            },
            {
              'id': 'MO', 'name': 'Modern', 'quelle': 'top8', 'art': 'anteil', 'zeit': '2w', 'zeitName': 'Letzte 2 Wochen',
              'bis': '2026-12-26', 'zahl': 635,
              'liste': [
                {'r': 'MO|2', 'n': 'Counterspell Control', 'st': 'S', 'a': 0.2, 'g': 'CONTROL'},
              ],
            },
          ],
          'decks': {
            'MO|1': [
              {
                't': 'Modern Challenge', 'p': '1', 'd': '2026-12-20', 'u': 'https://mtgtop8.com/event?e=1&d=1',
                'l': [[4, 'Lightning Bolt'], [4, 'Goblin Guide'], [20, 'Mountain'], [2, 'Gibt es nicht']],
                'sb': [[2, 'Boseiju, Who Endures']],
              },
            ],
          },
        },
      'pkm' => {
          'stand': '2026-12-26',
          'quellen': [{'id': 'limitless', 'name': 'Limitless', 'url': 'https://play.limitlesstcg.com'}],
          'formate': [
            {
              'id': 'STANDARD', 'name': 'Standard', 'quelle': 'limitless', 'art': 'quote', 'zeit': 'aktuell', 'zeitName': 'Aktuell',
              'von': '2026-11-20', 'bis': '2026-12-25', 'turniere': 12, 'zahl': 1400, 'minPartien': 100,
              'liste': [
                {
                  'r': 'STANDARD|pikachu', 'n': 'Pikachu Candy', 'st': 'S', 'w': 0.56, 's': 560, 'v': 440, 'a': 0.2, 'z': 280, 't': 5,
                  'g': [['Charizard', 30, 20]],
                },
                {'n': 'Charizard', 'st': 'B', 'w': 0.5, 's': 100, 'v': 100, 'a': 0.05, 'z': 60},
              ],
            },
          ],
          'decks': {
            'STANDARD|pikachu': [
              {'t': 'Online Cup', 'p': 1, 'd': '2026-12-20', 'z': 128, 'l': [[4, 'SV01-063'], [4, 'SV01-191'], [1, 'SV01-199'], [51, 'SV01-257']]},
            ],
          },
        },
      _ => {'stand': '2026-12-26', 'quellen': <Object>[], 'formate': <Object>[], 'decks': <String, Object>{}},
    };

final Map<String, Object> musterPrecons = {
  'stand': '2026-12-26',
  'decks': [
    {
      'n': 'Goblin Party', 's': 'CMM', 'd': '2023-08-04', 'a': 'Commander', 'k': ['CMM-236'],
      'l': [[1, 'CMM-396'], [1, 'CMM-404'], [97, 'LEA-295']],
    },
    {
      'n': 'Starter Rot', 's': 'NEO', 'd': '2022-02-18', 'a': 'Starter',
      'l': [[4, 'LEA-161'], [56, 'NEO-302']],
    },
  ],
};

SpielKatalog musterKatalog(String spiel) => SpielKatalog.parse(jsonEncode(musterKataloge[spiel]))!;

List<int> gepackt(Object json) => gzip.encode(utf8.encode(jsonEncode(json)));

/// Alle Dateien eines Spiels, wie sie veroeffentlicht werden.
Map<String, List<int>> musterDateien(String spiel) => {
      'katalog': gepackt(musterKataloge[spiel]!),
      'preise': gepackt({'asOf': '2026-12-26', 'prices': musterPreise[spiel]!}),
      'meta': gepackt(musterMeta(spiel)),
      if (spiel == 'mtg') 'precons': gepackt(musterPrecons),
      if (spiel == 'fw')
        'versionen': gepackt({
          'asOf': '2026-12-26',
          'ausgaben': {'5700': 'Awakened Pulse'},
          'versionen': {
            'FB01-001': [[760001, 5700, 100, [0]], [760002, 5700, 4500, [1]]],
          },
        }),
    };

Map<String, Object> musterIndex(Map<String, Map<String, List<int>>> spiele) => {
      'v': 1,
      'stand': '2026-12-26',
      'spiele': {
        for (final s in spiele.entries)
          s.key: {
            'preiseVom': '2026-12-26',
            'dateien': {
              for (final d in s.value.entries)
                d.key: {'groesse': d.value.length, 'sha': sha256.convert(d.value).toString().substring(0, 16)},
            },
          },
      },
    };

/// Ein Lager, dessen Dateien schon auf dem Geraet liegen. Ein Abgleich scheitert sofort.
SpielLager vollesLager(Spiel spiel, Directory ordner) {
  ordner.createSync(recursive: true);
  for (final e in musterDateien(spiel.id).entries) {
    File('${ordner.path}${Platform.pathSeparator}${e.key}.json.gz').writeAsBytesSync(e.value);
  }
  return SpielLager(spiel, basis: 'http://127.0.0.1:9', ordner: () async => ordner);
}
