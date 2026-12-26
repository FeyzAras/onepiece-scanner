import 'dart:convert';

import 'meta_model.dart';
import 'netz_datei.dart';

/// Eine Karte in einer Deckliste.
class DeckCard {
  final String id;
  final int qty;
  const DeckCard(this.id, this.qty);

  static DeckCard? fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String?;
    if (id == null) return null;
    return DeckCard(id, (j['qty'] as num?)?.toInt() ?? 1);
  }
}

/// Ein Turnierdeck von onepiecetopdecks.com.
///
/// Die Datei nutzt kurze Schluessel und die Kartenliste als Zeichenkette ("4xOP17-113 …"),
/// weil sie sonst mehrere Megabyte gross waere - sie wird aufs Handy geladen.
class Deck {
  final String name;
  final String? leaderId;
  final String? date;
  final String? region;
  final String? player;
  final String? placement;
  final String? tournament;
  final String? host;
  final String set;

  /// 'en' oder 'jp' - englisches oder japanisches Turnierformat.
  final String format;
  final List<DeckCard> cards;
  final int cardCount;

  /// Platz mal Groesse des Turniers, aus der Datenaufbereitung (scripts/meta.js). Ordnet die
  /// Listen eines Leaders: Ein Sieg im Regional steht vor einem Sieg im Laden.
  final int punkte;

  const Deck({
    required this.name,
    this.leaderId,
    this.date,
    this.region,
    this.player,
    this.placement,
    this.tournament,
    this.host,
    required this.set,
    required this.format,
    required this.cards,
    required this.cardCount,
    this.punkte = 1,
  });

  /// Datum als "2026-12-20", damit es sich als Text sortieren laesst. Leer, wenn unlesbar.
  String get tag {
    final teile = (date ?? '').split('/');
    if (teile.length != 3 || teile.any((t) => int.tryParse(t) == null)) return '';
    return '${teile[2]}-${teile[0].padLeft(2, '0')}-${teile[1].padLeft(2, '0')}';
  }

  bool get istJapanisch => format == 'jp';
  String get formatLabel => istJapanisch ? 'JP' : 'EN';

  /// "4xOP17-113 1xOP09-062" -> Kartenliste
  static List<DeckCard> parseCardList(String raw) {
    final cards = <DeckCard>[];
    for (final part in raw.split(' ')) {
      final idx = part.indexOf('x');
      if (idx <= 0) continue;
      final qty = int.tryParse(part.substring(0, idx));
      final id = part.substring(idx + 1);
      if (qty == null || qty <= 0 || id.isEmpty) continue;
      cards.add(DeckCard(id, qty));
    }
    return cards;
  }

  static Deck? fromJson(Map<String, dynamic> j) {
    final raw = j['c'];
    final cards = raw is String
        ? parseCardList(raw)
        : (raw as List? ?? [])
            .cast<Map<String, dynamic>>()
            .map(DeckCard.fromJson)
            .whereType<DeckCard>()
            .toList();
    if (cards.isEmpty) return null;
    return Deck(
      name: (j['n'] ?? 'Unbenannt') as String,
      leaderId: j['l'] as String?,
      date: j['d'] as String?,
      region: j['r'] as String?,
      player: j['p'] as String?,
      placement: j['pl'] as String?,
      tournament: j['t'] as String?,
      host: j['h'] as String?,
      set: (j['s'] ?? '') as String,
      format: (j['f'] ?? 'en') as String,
      cards: cards,
      cardCount: cards.fold(0, (s, c) => s + c.qty),
      punkte: j['w'] is num ? (j['w'] as num).toInt() : 1,
    );
  }
}

/// Wie gut ein Deck mit der eigenen Sammlung abgedeckt ist.
class DeckCoverage {
  final int owned;
  final int needed;
  const DeckCoverage(this.owned, this.needed);

  /// [besitz]: Exemplare je Kartennummer in der Sammlung, Artwork egal.
  factory DeckCoverage.von(Deck deck, int Function(String baseId) besitz) {
    var owned = 0;
    var needed = 0;
    for (final c in deck.cards) {
      needed += c.qty;
      owned += besitz(c.id).clamp(0, c.qty);
    }
    return DeckCoverage(owned, needed);
  }

  double get ratio => needed == 0 ? 0 : owned / needed;
  int get missing => needed - owned;
}

class DeckData {
  final String updatedAt;
  final String sourceName;
  final String? sourceUrl;
  final List<Deck> decks;

  /// Ranglisten der Leader je Set und Format, neuestes zuerst. Leer bei Dateien vor v0.17.
  final List<MetaRangliste> ranglisten;

  const DeckData({
    required this.updatedAt,
    required this.sourceName,
    this.sourceUrl,
    required this.decks,
    this.ranglisten = const [],
  });

  static DeckData? parse(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final decks = (map['decks'] as List? ?? [])
          .cast<Map<String, dynamic>>()
          .map(Deck.fromJson)
          .whereType<Deck>()
          .toList();
      if (decks.isEmpty) return null;
      final source = map['source'] as Map<String, dynamic>?;
      final urls = (source?['urls'] as List?)?.cast<Map<String, dynamic>>();
      return DeckData(
        updatedAt: (map['updatedAt'] ?? '') as String,
        sourceName: (source?['name'] ?? 'onepiecetopdecks.com') as String,
        sourceUrl: urls != null && urls.isNotEmpty ? urls.first['url'] as String? : null,
        decks: decks,
        ranglisten: [
          if (map['ranglisten'] is List)
            for (final r in map['ranglisten'] as List) ?MetaRangliste.ausTopdecks(r),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// Laedt die Decklisten. Die App bringt einen Stand mit; beim Start wird versucht,
/// eine neuere Fassung aus dem Projekt-Repository zu holen, damit neue Turnierdecks
/// ohne App-Update ankommen.
class DeckStore extends NetzDatei<DeckData> {
  static const remoteUrl = 'https://raw.githubusercontent.com/FeyzAras/onepiece-scanner/master/docs/data/decks.json';

  DeckStore({super.url = remoteUrl, super.ordner})
      : super(name: 'decks.json', asset: 'assets/decks.json', parse: DeckData.parse);

  /// Der juengere von zuletzt geladenem und mitgeliefertem Stand.
  @override
  Future<DeckData?> vorhanden() async {
    final (alt, mit) = await (gespeichert(), gebuendelt()).wait;
    if (alt == null || mit == null) return alt ?? mit;
    return mit.updatedAt.compareTo(alt.updatedAt) > 0 ? mit : alt;
  }
}
