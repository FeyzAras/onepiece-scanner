import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/karten_katalog.dart';
import 'package:onepiece_scanner/karten_view.dart' show euroLesen;
import 'package:onepiece_scanner/spiel.dart';

/// Der Reiter "Karten": "op18" muss auch die SP-Karten aus dem OP-18-Display finden,
/// und "Preis aufsteigend" darf Karten ohne Preis nicht nach vorn schieben.
void main() {
  OpCard karte(
    String id, {
    String name = 'Karte',
    String rarity = 'C',
    String typ = 'CHARACTER',
    List<String> farben = const ['Red'],
    List<String> produktSets = const [],
  }) {
    final baseId = id.replaceAll(RegExp(r'-ALT\d*$'), '');
    return OpCard(
      id: id,
      baseId: baseId,
      alt: id != baseId,
      name: name,
      rarity: rarity,
      cardType: typ,
      colors: farben,
      produktSets: produktSets,
      effect: '',
    );
  }

  final luffy = karte('OP18-001', name: 'Monkey.D.Luffy', rarity: 'L', typ: 'LEADER');
  final zoro = karte('OP18-010', name: 'Roronoa Zoro', rarity: 'SR', farben: const ['Green']);
  final zoroAlt = karte('OP18-010-ALT', name: 'Roronoa Zoro', rarity: 'SR', farben: const ['Green']);
  final bulk = karte('OP18-050', name: 'Bulk', rarity: 'C', typ: 'EVENT', farben: const ['Blue']);
  // SP-Karte mit fremder Nummer, aber aus dem OP-18-Display
  final newgateSp = karte('OP17-040-ALT2', name: 'Edward.Newgate', rarity: 'SR', produktSets: const ['OP18']);
  final alt = karte('OP01-001', name: 'Roronoa Zoro', rarity: 'L', typ: 'LEADER');
  final ohnePreis = karte('OP18-099', name: 'Ohne Preis', rarity: 'UC');
  final katalog = [alt, bulk, zoroAlt, newgateSp, luffy, zoro, ohnePreis];

  final preise = {
    'OP18-001': 2.50,
    'OP18-010': 1.00,
    'OP18-010-ALT': 40.00,
    'OP18-050': 0.10,
    'OP17-040-ALT2': 74.46,
    'OP01-001': 0.50,
  };
  double preisVon(OpCard k) => preise[k.id] ?? 0;

  List<String> ids(KatalogFilter f, [KatalogSortierung s = KatalogSortierung.nummer, Map<String, int> besitz = const {}]) =>
      KartenKatalog.anwenden(katalog, f, s, preisVon: preisVon, besitzVon: (k) => besitz[k.id] ?? 0)
          .map((k) => k.id)
          .toList();

  test('"op18" als Suche und als Set findet auch die SP-Karte aus dem Display', () {
    final erwartet = ['OP17-040-ALT2', 'OP18-001', 'OP18-010', 'OP18-010-ALT', 'OP18-050', 'OP18-099'];
    expect(ids(const KatalogFilter(suche: 'op18')), erwartet);
    expect(ids(const KatalogFilter(set: 'OP18')), erwartet);
  });

  test('Preis aufsteigend und absteigend - Karten ohne Preis immer am Ende', () {
    const f = KatalogFilter(set: 'OP18');
    expect(ids(f, KatalogSortierung.preisAuf),
        ['OP18-050', 'OP18-010', 'OP18-001', 'OP18-010-ALT', 'OP17-040-ALT2', 'OP18-099']);
    expect(ids(f, KatalogSortierung.preisAb),
        ['OP17-040-ALT2', 'OP18-010-ALT', 'OP18-001', 'OP18-010', 'OP18-050', 'OP18-099']);
  });

  test('Preisspanne auf den Cent genau, Karten ohne Preis fallen heraus', () {
    expect(ids(const KatalogFilter(preisVon: 0.10, preisBis: 1.00)), ['OP01-001', 'OP18-010', 'OP18-050']);
    expect(ids(const KatalogFilter(preisVon: 50)), ['OP17-040-ALT2']);
    expect(ids(const KatalogFilter(preisBis: 0.09)), isEmpty);
  });

  test('Seltenheit, Farbe, Typ und Motiv grenzen ein', () {
    expect(ids(const KatalogFilter(seltenheiten: {'L'})), ['OP01-001', 'OP18-001']);
    expect(ids(const KatalogFilter(farben: {'Green'})), ['OP18-010', 'OP18-010-ALT']);
    expect(ids(const KatalogFilter(typen: {'EVENT'})), ['OP18-050']);
    expect(ids(const KatalogFilter(set: 'OP18', motive: MotivFilter.alternativ)), ['OP17-040-ALT2', 'OP18-010-ALT']);
    expect(ids(const KatalogFilter(suche: 'zoro', motive: MotivFilter.normal)), ['OP01-001', 'OP18-010']);
  });

  test('Besitz: habe ich / fehlt mir', () {
    const besitz = {'OP18-010': 2};
    expect(ids(const KatalogFilter(set: 'OP18', besitz: BesitzFilter.besessen), KatalogSortierung.nummer, besitz),
        ['OP18-010']);
    expect(
        ids(const KatalogFilter(suche: 'zoro', besitz: BesitzFilter.fehlend), KatalogSortierung.nummer, besitz),
        ['OP01-001', 'OP18-010-ALT']);
  });

  test('Seltenheit: seltenste zuerst, Parallelen vor Normalversionen, dann die teurere', () {
    expect(ids(const KatalogFilter(set: 'OP18'), KatalogSortierung.seltenheit),
        ['OP17-040-ALT2', 'OP18-010-ALT', 'OP18-010', 'OP18-001', 'OP18-099', 'OP18-050']);
  });

  test('Name A-Z und Z-A', () {
    expect(ids(const KatalogFilter(set: 'OP18'), KatalogSortierung.nameAuf).first, 'OP18-050');
    expect(ids(const KatalogFilter(set: 'OP18'), KatalogSortierung.nameAb).first, 'OP18-010');
  });

  test('Set-Liste: Booster zuerst, neueste vorn; Seltenheiten in gewohnter Folge', () {
    final codes = KartenKatalog.setCodes([
      karte('OP01-001'),
      karte('ST10-001'),
      karte('OP18-001'),
      karte('EB05-001'),
      karte('P-001'),
      karte('PRB01-001'),
      karte('OP09-001'),
    ]);
    expect(codes, ['OP18', 'OP09', 'OP01', 'EB05', 'ST10', 'PRB01', 'P']);
    expect(KartenKatalog.seltenheiten([karte('A-1', rarity: 'P'), karte('A-2', rarity: 'SP CARD'), karte('A-3', rarity: 'C')]),
        ['C', 'SP CARD', 'P']);
    expect(Spiel.onePiece.seltenheitKurz('SP CARD'), 'SP');
  });

  test('Filter zaehlen und zuruecksetzen', () {
    const f = KatalogFilter(suche: 'zoro', set: 'OP18', farben: {'Green'}, preisVon: 1);
    expect(f.anzahlFilter, 2);
    expect(f.leer, isFalse);
    final ohne = f.ohneFilter();
    expect(ohne.suche, 'zoro');
    expect(ohne.set, 'OP18');
    expect(ohne.anzahlFilter, 0);
    expect(f.mit(setLoeschen: true, preisLoeschen: true).set, isNull);
    expect(const KatalogFilter().leer, isTrue);
  });

  test('Euro-Betraege lesen wie getippt', () {
    expect(euroLesen('1,50'), 1.5);
    expect(euroLesen('1.50'), 1.5);
    expect(euroLesen(' 2 € '), 2);
    expect(euroLesen('1.234,56'), 1234.56);
    expect(euroLesen(''), isNull);
    expect(euroLesen('abc'), isNull);
    expect(euroLesen('-1'), isNull, reason: 'Preise sind nie negativ');
    expect(euroLesen('−0,50', mitVorzeichen: true), -0.5);
  });
}
