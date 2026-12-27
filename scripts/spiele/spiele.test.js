const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");

const G = require("./gemeinsam");
const { leseObjekt, ausTar } = require("./ts-literal");
const M = require("./magic");
const P = require("./pokemon");
const L = require("./lorcana");
const F = require("./fusionworld");
const FF = require("./finalfantasy");
const T8 = require("./meta-top8");
const PG = require("./meta-playgroup");
const LT = require("./meta-limitless");
const PC = require("./precons");
const lauf = require("./lauf");

const cm = (eintraege) => ({ preise: new Map(Object.entries(eintraege).map(([id, p]) => [Number(id), p])) });

test("preisAus: Reihenfolge, Zusatz und leere Werte", () => {
  assert.equal(G.preisAus({ trend: 0, avg: null, avg7: 1.234 }), 1.23);
  assert.equal(G.preisAus({ trend: 5, "trend-foil": 9 }, "-foil"), 9);
  assert.equal(G.preisAus({ trend: 0 }), null);
  assert.equal(G.preisAus(undefined), null);
});

test("Nummern stehen wie im Album: 2 vor 10, Zahlen vor Kuerzeln", () => {
  assert.deepEqual(["TG01", "10", "2", "10a", "1"].sort(G.nummernFolge), ["1", "2", "10", "10a", "TG01"]);
});

test("Verlauf: drei Wochen taeglich, davor woechentlich, hoechstens gut ein Jahr", () => {
  const heute = "2026-12-26";
  const tage = Array.from({ length: 500 }, (_, i) => new Date(Date.parse(heute) - i * 86400_000).toISOString().slice(0, 10));
  const bleibt = G.tageAusduennen(tage, heute);
  assert.equal(bleibt.at(-1), heute);
  assert.equal(bleibt.filter((t) => t >= "2026-12-05").length, 22);
  assert.ok(bleibt.length < 90, `${bleibt.length} Tage`);
  assert.ok(bleibt[0] >= "2025-11-20");
  // Ein zweiter Durchgang aendert nichts mehr
  assert.deepEqual(G.tageAusduennen(bleibt, heute), bleibt);
});

test("Verlauf: haengt heute an, ersetzt denselben Tag, laesst Cent-Karten weg", () => {
  const alt = { dates: ["2026-12-24", "2026-12-25"], prices: { "A-1": [100, 110], "A-2": [3, 3], "A-3": [500, null] } };
  const neu = G.verlaufFortschreiben(alt, "2026-12-26", { "A-1": 1.2, "A-2": 0.03, "A-4": 9 }, 50);
  assert.deepEqual(neu.dates, ["2026-12-24", "2026-12-25", "2026-12-26"]);
  assert.deepEqual(neu.prices, { "A-1": [100, 110, 120], "A-3": [500, null, null], "A-4": [null, null, 900] });
  const nochmal = G.verlaufFortschreiben(neu, "2026-12-26", { "A-1": 1.3 }, 50);
  assert.deepEqual(nochmal.prices["A-1"], [100, 110, 130]);
  assert.deepEqual(G.verlaufFortschreiben(null, "2026-12-26", { "A-1": 1 }, 0), { dates: ["2026-12-26"], prices: { "A-1": [100] } });
});

test("TypeScript-Leser: Texte, Listen, Kommentare, Namen, zusammengesetzte Texte", () => {
  const o = leseObjekt(`import x from "y"
    // Kommentar { mit Klammer
    const card: Card = { set: Set, name: { en: "Pika\\u00e9", 'de': \`Pika\` }, hp: 60, 30: 'x',
      variants: [{ type: "normal", }, ], text: "a " + "b", ok: true, /* weg */ nichts: null, }
    export default card`);
  assert.deepEqual(o, {
    set: { ref: "Set" }, name: { en: "Pikaé", de: "Pika" }, hp: 60, 30: "x",
    variants: [{ type: "normal" }], text: "a b", ok: true, nichts: null,
  });
  assert.throws(() => leseObjekt("const a = { b: process.exit() }"));
  assert.throws(() => leseObjekt("nichts"));
});

test("tar: Pfade mit Vorsatz und lange Namen", () => {
  const kopf = (name, groesse, art = "0", vorsatz = "") => {
    const b = Buffer.alloc(512);
    b.write(name, 0);
    b.write(groesse.toString(8).padStart(11, "0"), 124);
    b.write(art, 156);
    b.write(vorsatz, 345);
    return b;
  };
  const voll = (t) => Buffer.concat([Buffer.from(t)], 512);
  const pax = "30 path=lang/umlaut-datei.ts\n";
  const gelesen = [];
  ausTar(
    Buffer.concat([kopf("a.ts", 3, "0", "repo/data"), voll("abc"), kopf("x", pax.length, "x"), voll(pax), kopf("kurz", 2), voll("de"), Buffer.alloc(1024)]),
    (p, b) => gelesen.push([p, b.toString()]),
  );
  assert.deepEqual(gelesen, [["repo/data/a.ts", "abc"], ["lang/umlaut-datei.ts", "de"]]);
});

// ------------------------------------------------------------------------------- Magic

const magicKarte = (o) => ({
  id: "uuid-1", name: "Testkarte", layout: "normal", set: "neo", set_name: "Kamigawa", released_at: "2022-02-18", collector_number: "172",
  rarity: "rare", finishes: ["nonfoil", "foil"], games: ["paper"], type_line: "Artifact Creature — Test", colors: ["R"], color_identity: ["R"],
  cmc: 3, legalities: { modern: "legal", commander: "legal", vintage: "legal" }, keywords: [], oracle_text: "", cardmarket_id: 5, ...o,
});

test("Magic: Kategorie, Hoechstzahl und Kommandeur-Eigenschaften", () => {
  assert.equal(M.kategorie("Legendary Artifact Creature — Golem"), "CREATURE");
  assert.equal(M.kategorie("Artifact Land"), "LAND");
  assert.equal(M.kategorie("Instant // Land"), "INSTANT");
  assert.equal(M.hoechstzahl(magicKarte({ type_line: "Basic Land — Forest" })), 99);
  assert.equal(M.hoechstzahl(magicKarte({ oracle_text: "A deck can have any number of cards named Relentless Rats." })), 99);
  assert.equal(M.hoechstzahl(magicKarte({ oracle_text: "A deck can have up to seven cards named Seven Dwarves." })), 7);
  assert.equal(M.hoechstzahl(magicKarte({})), 0);
  const e = (o) => M.eigenschaften(magicKarte(o));
  assert.equal(e({ type_line: "Legendary Creature — Elf" }), M.FLAG.kommandeur);
  assert.equal(e({ type_line: "Legendary Creature — Elf", keywords: ["Partner"] }), M.FLAG.kommandeur | M.FLAG.partner);
  assert.equal(e({ type_line: "Legendary Planeswalker — X", oracle_text: "X can be your commander." }), M.FLAG.kommandeur);
  assert.equal(e({ type_line: "Legendary Planeswalker — X" }), 0);
  assert.equal(e({ type_line: "Legendary Artifact — Vehicle", power: "3" }), M.FLAG.kommandeur);
  assert.equal(e({ type_line: "Legendary Enchantment — Background" }), M.FLAG.hintergrund);
  assert.equal(e({ type_line: "Artifact", game_changer: true }), M.FLAG.gameChanger);
});

test("Magic: Formate als Bits, Vintage-Beschraenkung getrennt", () => {
  const bit = (f) => 1 << M.FORMATE.indexOf(f);
  assert.equal(M.formatBits({ modern: "legal", legacy: "banned", vintage: "restricted" }), bit("modern") | bit("vintage") | M.BESCHRAENKT);
});

test("Magic: Katalog ordnet Sets nach Datum und fasst Nachdrucke zu einer Spielkarte zusammen", () => {
  const k = M.baueKatalog(
    [
      magicKarte({ id: "a", collector_number: "10" }),
      magicKarte({ id: "b", collector_number: "2", name: "Zweite" }),
      magicKarte({ id: "c", set: "one", set_name: "Phyrexia", released_at: "2023-02-10", finishes: ["foil"] }),
      magicKarte({ id: "d", digital: true }),
      magicKarte({ id: "e", layout: "token" }),
      magicKarte({ id: "f", name: "Sol Ring // Sol Ring", layout: "reversible_card", collector_number: "9", card_faces: [{ name: "Sol Ring", type_line: "Artifact", colors: [], cmc: 1 }], type_line: undefined, colors: undefined, cmc: undefined }),
    ],
    new Map([["Testkarte", "Testkarte DE"]]),
    new Map([["NEO", 302]]),
  );
  assert.deepEqual(k.sets.map((s) => s[0]), ["ONE", "NEO"]);
  assert.equal(k.sets[1][3], 302);
  assert.deepEqual(k.karten.NEO.map((x) => x[0]), ["2", "9", "10"]);
  assert.equal(k.karten.NEO[2][1], k.karten.ONE[0][1], "gleiche Spielkarte");
  assert.equal(k.gruppen[k.karten.NEO[2][1]][1], "Testkarte DE");
  assert.equal(k.gruppen[k.karten.NEO[1][1]][0], "Sol Ring");
  assert.deepEqual(k.karten.ONE[0].slice(3), ["c", 2, 5]);
});

test("Magic: Groesse des Grundsets, wo keine Zahl aufgedruckt ist", () => {
  // Karten: [Nummer, Spielkarte]. Je Set 10 Grundkarten 1-10
  const grund = Array.from({ length: 10 }, (_, i) => [String(i + 1), i]);
  const zweit = [["11", 0], ["12", 1], ["13", 2]]; // dieselben Karten, anderes Motiv
  const neue = [["11", 90], ["12", 91], ["13", 92]]; // ganz andere Karten
  assert.ok(M.istGrundset([...grund, ...zweit], 10, "expansion"));
  assert.ok(M.istGrundset([...grund, ...zweit], 10, "commander"), "lauter Zweitmotive - die Art ist egal");
  assert.ok(M.istGrundset([...grund, ...neue], 10, "masters"), "Booster-Set, Beilagen dahinter");
  assert.ok(!M.istGrundset([...grund, ...neue], 10, "commander"), "die anderen Karten gehoeren zum Produkt");
  assert.ok(!M.istGrundset([...grund, ...neue], 2, "draft_innovation"), "Jumpstart: 2 von 13 sind kein Grundset");
  assert.ok(!M.istGrundset([["80a", 0], ["80b", 0], ["81", 1]], 2, "expansion"), "Nummern bis 2 fehlen");
  assert.ok(!M.istGrundset(grund, 10, "expansion"), "nichts dahinter - keine Zahl noetig");
  assert.ok(!M.istGrundset([...grund, ...zweit], undefined, "expansion"));

  const katalog = () => ({
    sets: [["BLB", "Bloomburrow", "2024-08-02", 0], ["NEO", "Kamigawa", "2022-02-18", 302], ["BLC", "Commander", "2024-08-02", 0]],
    karten: { BLB: [...grund, ...zweit], NEO: [...grund, ...zweit], BLC: [...grund, ...neue] },
  });
  const liste = [{ code: "BLB", baseSetSize: 10, type: "expansion" }, { code: "NEO", baseSetSize: 10, type: "expansion" }, { code: "BLC", baseSetSize: 10, type: "commander" }];
  const groessen = (k) => k.sets.map((s) => s[3]);
  assert.deepEqual(groessen(M.ergaenzeGroessen(katalog(), liste, null)), [10, 302, 0], "die aufgedruckte Zahl gilt immer");
  // MTGJSON faellt aus: Der letzte Stand bleibt, sonst waere ein komplettes Set ueber Nacht keins mehr
  assert.deepEqual(groessen(M.ergaenzeGroessen(katalog(), null, { sets: [["BLB", "", "", 10]] })), [10, 302, 0]);
  assert.deepEqual(groessen(M.ergaenzeGroessen(katalog(), null, null)), [0, 302, 0]);
});

test("Magic: Preise - Foil als eigene Fassung, reine Foils ohne Zusatz", () => {
  const katalog = { karten: { NEO: [["1", 0, "R", "x", 3, 5], ["2", 0, "R", "x", 2, 6], ["3", 0, "R", "x", 1, 7], ["4", 0, "R", "x", 1, 0]] } };
  const p = M.preiseFuer(katalog, cm({ 5: { trend: 1, "trend-foil": 4 }, 6: { trend: 0, "trend-foil": 8 }, 7: { trend: 2, "trend-foil": 9 } }));
  assert.deepEqual(p, { "NEO-1": 1, "NEO-1-FOIL": 4, "NEO-2": 8, "NEO-3": 2 });
});

test("Magic: deutsche Namen nur, wenn sie abweichen", () => {
  const de = M.deutscheNamen({
    "Sol Ring": [{ foreignData: [{ language: "German", name: "Sonnenring" }] }],
    Nazgul: [{ foreignData: [{ language: "German", name: "Nazgul" }] }],
    Ohne: [{}],
  });
  assert.deepEqual([...de], [["Sol Ring", "Sonnenring"]]);
});

// ----------------------------------------------------------------------------- Pokemon

test("Pokemon: Fassungen mit eigenen Cardmarket-Nummern", () => {
  const v = (type, id, mehr = {}) => ({ type, thirdParty: { cardmarket: id }, ...mehr });
  assert.deepEqual(P.fassungen({ variants: [v("normal", 1), v("reverse", 2)] }), { id: 1, idFoil: 2, foil: true });
  assert.deepEqual(P.fassungen({ thirdParty: { cardmarket: 7 }, variants: [{ type: "holo" }] }), { id: 7, idFoil: 7, foil: false });
  assert.deepEqual(P.fassungen({ thirdParty: { cardmarket: 7 }, variants: { normal: true, reverse: true } }), { id: 7, idFoil: 7, foil: true });
  // Stempel und Uebergroesse zaehlen nicht als Grundfassung
  assert.equal(P.fassungen({ variants: [v("holo", 9, { size: "jumbo" }), v("holo", 8, { stamp: ["x"] }), v("holo", 3)] }).id, 3);
});

test("Pokemon: Katalog - Formate, Nachdruck macht alte Drucke wieder legal, Pocket bleibt weg", () => {
  const karte = (o) => ({ name: { en: "Rare Candy", de: "Sonderbonbon" }, category: "Trainer", trainerType: "Item", rarity: "Common", variants: [{ type: "normal" }], ...o });
  const k = P.baueKatalog({
    serien: new Map([["SV", { id: "sv" }], ["BW", { id: "bw" }], ["P", { id: "tcgp" }]]),
    sets: new Map([
      ["SV/Neu", { id: "sv09", name: { en: "New", de: "Neu" }, releaseDate: "2026-01-01", cardCount: { official: 100 }, abbreviations: { official: "NEW" } }],
      ["BW/Alt", { id: "bw1", name: { en: "Old" }, releaseDate: "2011-01-01", cardCount: { official: 114 } }],
      ["P/Pocket", { id: "A1", name: { en: "Pocket" } }],
    ]),
    karten: [
      { set: "SV/Neu", nr: "010", k: karte({ regulationMark: "I" }) },
      { set: "BW/Alt", nr: "85", k: karte({}) },
      { set: "BW/Alt", nr: "86", k: karte({ name: { en: "Verboten" } }) },
      { set: "SV/Neu", nr: "002", k: karte({ name: { en: "Fire Energy" }, category: "Energy", energyType: "Normal" }) },
      { set: "P/Pocket", nr: "1", k: karte({}) },
    ],
    legal: { standard: new Set(["I"]), serien: new Set(["sv", "bw"]), gesperrt: new Set(["bw1-86"]) },
  });
  assert.deepEqual(k.sets.map((s) => s[0]), ["SV09", "BW1"]);
  assert.equal(k.sets[0][1], "Neu (New)");
  const g = (code, i) => k.gruppen[k.karten[code][i][1]];
  assert.deepEqual([g("BW1", 0)[0], g("BW1", 0)[1], g("BW1", 0)[6]], ["Rare Candy", "Sonderbonbon", 3]);
  assert.equal(g("BW1", 1)[6], 0);
  assert.deepEqual([g("SV09", 0)[6], g("SV09", 0)[7], g("SV09", 0)[8]], [3, P.FLAG.standardenergie, 99]);
});

test("Pokemon: gleicher Name, andere Attacken - verschiedene Spielkarten", () => {
  const a = { category: "Pokemon", name: { en: "Pikachu" }, hp: 60, attacks: [{ name: { en: "Gnaw" }, damage: 10 }] };
  assert.equal(P.spielSchluessel(a), P.spielSchluessel({ ...a, rarity: "Rare" }));
  assert.notEqual(P.spielSchluessel(a), P.spielSchluessel({ ...a, hp: 70 }));
});

// ----------------------------------------------------------------------------- Lorcana

test("Lorcana: Kennungen aus dem Aufdruck", () => {
  assert.deepEqual(L.leseKennung("101/204 • EN • 1"), { nr: "101", von: "204", set: "1" });
  assert.deepEqual(L.leseKennung("9a/9 • EN • 3"), { nr: "9a", von: "9", set: "3" });
  assert.equal(L.leseKennung("quatsch"), null);
  assert.deepEqual(L.kennungFuer({ fullIdentifier: "9/P2 • EN • 5", number: 9, setCode: "5" }), { code: "P2", nr: "9" });
  assert.deepEqual(L.kennungFuer({ fullIdentifier: "101/204 • EN • 1", number: 101, setCode: "1" }), { code: "S1", nr: "101" });
  assert.equal(
    L.pfadAus("https://www.cardmarket.com/en/Lorcana/Products/Singles/The-First-Chapter/Dr-Faciliers-Cards?language=1"),
    "The-First-Chapter/Dr-Faciliers-Cards",
  );
  assert.equal(L.pfadAus("https://boese.example/x"), "");
});

test("Lorcana: Sonderregeln fuer die Anzahl", () => {
  assert.equal(L.hoechstzahl({ fullText: "You may have up to 99 copies of\nDalmatian Puppy in your deck." }), 99);
  assert.equal(L.hoechstzahl({ fullText: "Evasive" }), 0);
});

// ------------------------------------------------------------------------ Fusion World

const fwProdukt = (id, name, nummer, mehr = {}) => ({
  productId: id, name,
  extendedData: Object.entries({ Number: nummer, Rarity: "C", CardType: "Battle", Color: "Red", Cost: "2(R)", Power: "20000", ...mehr }).map(([n, value]) => ({ name: n, value })),
});
const fwGruppen = (extra = []) => [
  {
    gruppe: { abbreviation: "FB01", name: "Awakened Pulse", publishedOn: "2024-02-23" },
    produkte: [fwProdukt(10, "Son Goku - FB01-001", "FB01-001"), fwProdukt(11, "Son Goku - FB01-001 (Alternate Art)", "FB01-001"), fwProdukt(12, "Booster Box", undefined), ...extra],
    preise: [{ productId: 10, marketPrice: 1 }, { productId: 11, marketPrice: 30 }],
  },
  {
    gruppe: { abbreviation: "FB01_PR", name: "Awakened Pulse Pre-Release Cards", publishedOn: "2024-02-16" },
    produkte: [fwProdukt(20, "Son Goku - FB01-001", "FB01-001")],
    preise: [],
  },
];
const fwCm = () => {
  const p = (idProduct, idExpansion, name) => ({ idProduct, idExpansion, name, dateAdded: "2024-02-18" });
  return {
    asOf: "2026-12-26",
    produkte: [
      p(1, 100, "Son Goku // Son Goku (FB01-001) [Fusion World]"), p(2, 100, "Son Goku // Son Goku (FB01-001) [Fusion World]"),
      p(3, 200, "Son Goku // Son Goku (FB01-001) [Fusion World]"), p(4, 300, "Son Goku // Son Goku (FB01-001) [Fusion World]"), p(5, 400, "Vegeta (BT1-001)"),
    ],
    nonsingles: [
      p(90, 100, "Awakened Pulse Booster [Fusion World]"), p(91, 200, "Awakened Pulse Booster [Fusion World] (Non-English)"), p(92, 300, "Pre-Release Pack - FB01 Awakened Pulse"),
    ],
    preise: new Map([[1, { trend: 25 }], [2, { trend: 0.1 }], [3, { trend: 3 }], [4, { trend: 2 }]]),
  };
};

test("Fusion World: Fassungen, Preise nach Rang, Release-Event-Pack", () => {
  const { katalog, preise, versionen } = F.baue(fwGruppen(), fwCm());
  assert.deepEqual(katalog.karten.FB01.map((k) => [k[0], k[3], k[9]]), [["001", "10", ""], ["001-ALT", "11", "Alternate Art"], ["001-ALT2", "20", "Release Event"]]);
  assert.deepEqual(preise, { "FB01-001": 0.1, "FB01-001-ALT": 25, "FB01-001-ALT2": 2 });
  assert.deepEqual(versionen.versionen["FB01-001"].map((v) => [v[0], v[3]]), [[2, [0]], [4, [2]], [3, []], [1, [1]]]);
  assert.equal(versionen.versionen["FB01-001"][0][4], "Son-Goku-Son-Goku-FB01-001-Fusion-World");
});

test("Fusion World: Eine Fassung behaelt ihren Platz, auch wenn spaeter eine dazukommt", () => {
  const erster = F.baue(fwGruppen(), fwCm()).katalog;
  // Neue Fassung im Stammset: Ohne festen Platz stuende sie vor dem Release-Event-Druck
  const neu = [fwProdukt(30, "Son Goku - FB01-001 (Super Alternate Art)", "FB01-001")];
  const zweiter = F.baue(fwGruppen(neu), fwCm(), erster).katalog;
  assert.deepEqual(zweiter.karten.FB01.map((k) => [k[0], k[3]]), [["001", "10"], ["001-ALT", "11"], ["001-ALT2", "20"], ["001-ALT3", "30"]]);
  // Verschwindet eine Fassung, ruecken die anderen nicht nach
  const ohne = fwGruppen(neu);
  ohne[0].produkte = ohne[0].produkte.filter((p) => p.productId !== 11);
  assert.deepEqual(F.baue(ohne, fwCm(), zweiter).katalog.karten.FB01.map((k) => k[0]), ["001", "001-ALT2", "001-ALT3"]);
});

test("Fusion World: Namen zerlegen", () => {
  assert.deepEqual(F.zerlegeName("Son Goku - FB01-001 (Alternate Art)", "FB01-001"), { name: "Son Goku", zusatz: "Alternate Art" });
  assert.deepEqual(F.zerlegeName("Energy Marker (E01-01)", "E01-01"), { name: "Energy Marker", zusatz: "" });
});

const ffProdukt = (productId, name, nummer, mehr = {}) => ({
  productId, name,
  extendedData: Object.entries({ Number: nummer, Rarity: "Hero", CardType: "Forward", Element: "Fire", Job: "SOLDIER", Category: "VII", Cost: "3", Power: "7000", ...mehr })
    .filter(([, value]) => value !== undefined).map(([n, value]) => ({ name: n, value })),
});
const ffGruppen = () => {
  const preis = (productId, subTypeName, marketPrice) => ({ productId, subTypeName, marketPrice });
  return [
    {
      gruppe: { name: "Beispiel-Booster", publishedOn: "2026-05-01T00:00:00" },
      produkte: [
        ffProdukt(1, "Cloud EX", "30-001H"), ffProdukt(2, "Cloud EX (Full Art)", "30-001H"),
        ffProdukt(3, "Tifa", "30-002C"), ffProdukt(4, "Booster Box", undefined),
        ffProdukt(5, "Auron LB", "30-003R", { Element: "Water;Dark" }),
      ],
      preise: [preis(1, "Normal", 1), preis(1, "Foil", 2), preis(2, "Foil", 50), preis(3, "Foil", 0.4), preis(5, "Normal", 1)],
    },
    {
      gruppe: { name: "Beispiel Starter Set", publishedOn: "2026-04-01T00:00:00" },
      produkte: [ffProdukt(11, "Tifa", "30-002C")],
      preise: [preis(11, "Normal", 0.2)],
    },
    {
      gruppe: { name: "FF: Promo Cards", publishedOn: "2017-01-01T00:00:00" },
      produkte: [
        ffProdukt(21, "Cloud EX - PR-160/30-001H (Full Art)", "PR-160/30-001H"), ffProdukt(22, "Sephiroth (July 2022)", "PR-161/29-005H"),
        ffProdukt(23, "Quina (Full Art)", "PR-162/3-133R"),
      ],
      preise: [preis(21, "Foil", 9), preis(22, "Foil", 3), preis(23, "Foil", 4)],
    },
  ];
};
const ffCm = () => {
  const p = (idProduct, idExpansion, name) => ({ idProduct, idExpansion, name });
  return {
    asOf: "2026-12-26",
    produkte: [
      // Die Full Art hat die kleinere Produktnummer: Sie faellt nur am Preis auf
      p(501, 100, "Cloud (30-001)"), p(502, 100, "Cloud (30-001)"), p(503, 100, "Tifa (30-002)"), p(507, 100, "Auron (30-003)"),
      p(504, 200, "Cloud (30-001)"), p(505, 200, "Sephiroth (29-005)"), p(506, 300, "Quina (3-133)"),
    ],
    preise: new Map([
      [501, { trend: 0, "trend-foil": 60 }], [502, { trend: 1, "trend-foil": 2.5 }], [503, { trend: 0.1, "trend-foil": 0.3 }],
      [504, { "trend-foil": 8 }], [505, { trend: 3 }], [506, { "trend-foil": 5 }], [507, { trend: 0.02, low: 10, avg: 12 }],
    ]),
  };
};

test("Final Fantasy: Nummern lesen - vorn der Druck, hinten die Karte", () => {
  assert.deepEqual(FF.leseNummer("30-076L"), { set: "30", nr: "076", original: "30-076" });
  assert.deepEqual(FF.leseNummer("Re-137C/16-099C"), { set: "RE", nr: "137", original: "16-099" });
  assert.deepEqual(FF.leseNummer("PR-9"), { set: "PR", nr: "009", original: "PR-009" });
  assert.deepEqual(FF.leseNummer("PR-012/3-045H"), { set: "PR", nr: "012", original: "3-045" });
  for (const nichts of [undefined, "", "Booster", "30"]) assert.equal(FF.leseNummer(nichts), null);
});

test("Final Fantasy: Namen zerlegen", () => {
  assert.deepEqual(FF.zerlegeName("Cloud LB - PR-160/22-120H (Full Art)"), { name: "Cloud", zusatz: "Full Art", ex: false, lb: true });
  assert.deepEqual(FF.zerlegeName("Ifrit (XVI)"), { name: "Ifrit (XVI)", zusatz: "", ex: false, lb: false });
  assert.deepEqual(FF.zerlegeName("Tifa (Common)"), { name: "Tifa", zusatz: "", ex: false, lb: false });
  assert.equal(FF.zerlegeName("Yuna (July 2022)").zusatz, "Juli 2022");
});

test("Final Fantasy: Katalog - Starter-Karte und Booster-Foil sind ein Druck, Promos zaehlen zur Originalnummer", () => {
  const k = FF.baueKatalog(ffGruppen(), ffCm());
  assert.deepEqual(k.sets.map((s) => s[0]), ["30", "PR"]);
  assert.deepEqual(k.karten["30"].map((z) => [z[0], z[3], z[4], z[5], z[9]]), [
    ["001", "1", 3, 502, ""], ["001-ALT", "2", 2, 501, "Full Art"], ["002", "3", 3, 503, ""], ["003", "5", 1, 507, ""],
  ]);
  const gruppe = (set, nr) => k.gruppen[k.karten[set].find((z) => z[0] === nr)[1]];
  assert.equal(gruppe("PR", "160"), gruppe("30", "001"), "im Deck dieselbe Karte");
  assert.deepEqual([gruppe("30", "001")[0], gruppe("30", "001")[9], gruppe("30", "001")[7]], ["Cloud", "30-001", FF.FLAG.ex]);
  assert.deepEqual([gruppe("30", "003")[3], gruppe("30", "003")[7]], ["AD", FF.FLAG.limitBreak]);
  // Die einzige Sonderfassung ohne Produkt bekommt das einzige uebrige Produkt ihrer Nummer
  assert.deepEqual(k.karten.PR.map((z) => z[5]), [504, 505, 506]);
});

test("Final Fantasy: Preise je Fassung, ein unsinniger Trend gilt nicht", () => {
  const k = FF.baueKatalog(ffGruppen(), ffCm());
  assert.deepEqual(FF.preiseFuer(k, ffCm()), {
    "30-001": 1, "30-001-FOIL": 2.5, "30-001-ALT": 60, "30-002": 0.1, "30-002-FOIL": 0.3, "30-003": 12,
    "PR-160": 8, "PR-161": 3, "PR-162": 5,
  });
  assert.equal(FF.preisVon({ trend: 0.02, low: 10, avg: 0.02 }), 10);
  assert.equal(FF.preisVon({ trend: 6, low: 10 }), 6);
});

test("Final Fantasy: Fassungen behalten Platz und Foil-Fassung", () => {
  const erster = FF.baueKatalog(ffGruppen(), ffCm());
  const neu = ffGruppen();
  // Eine weitere Fassung, die nach der ueblichen Folge vor der Full Art stuende, und kein Foil-Preis mehr
  neu[0].produkte.push(ffProdukt(0, "Cloud EX (Sign Version)", "30-001H"), ffProdukt(6, "Cloud EX (Prerelease Promo)", "30-001H"));
  neu[0].preise = neu[0].preise.filter((p) => !(p.productId === 1 && p.subTypeName === "Foil"));
  const zweiter = FF.baueKatalog(neu, ffCm(), erster);
  assert.deepEqual(zweiter.karten["30"].filter((z) => z[0].startsWith("001")).map((z) => [z[0], z[3], z[4]]), [
    ["001", "1", 3], ["001-ALT", "2", 2], ["001-ALT2", "6", 1], ["001-ALT3", "0", 1],
  ]);
  // Faellt die Booster-Karte weg, behaelt die aus dem Starter-Deck ihren Platz
  const ohne = ffGruppen();
  ohne[0].produkte = ohne[0].produkte.filter((p) => p.productId !== 2);
  assert.deepEqual(FF.baueKatalog(ohne, ffCm(), zweiter).karten["30"].map((z) => z[0]), ["001", "002", "003"]);
});

// ------------------------------------------------------------------------- Ranglisten

test("MTGTop8: Zeitraeume, Decktypen und Deckzeilen lesen", () => {
  const html = `<a href="?f=MO&meta=51&a="><div class=x>Last 2 Months</div></a><a href="?f=MO&meta=54&a="><div>Last 2 Weeks</div></a>
    <div class=S14 align=center>635 decks</div><div class=meta_arch align=center>AGGRO 44%</div>
    <div class=S14><a href=archetype?a=193&meta=54&f=MO>Boros Aggro</a></div> <div> <div class=S14>11 %</div></div>
    <div class=meta_arch>CONTROL 20%</div><div><a href=archetype?a=9&meta=54&f=MO>Dimir &amp; Co</a></div><div>3 %</div>`;
  assert.deepEqual(T8.leseZeitraeume(html).map((z) => z.name), ["Last 2 Months", "Last 2 Weeks"]);
  const { typen, decks } = T8.leseDecktypen(html);
  assert.equal(decks, 635);
  assert.deepEqual(typen, [{ a: "193", n: "Boros Aggro", w: 0.11, g: "AGGRO" }, { a: "9", n: "Dimir & Co", w: 0.03, g: "CONTROL" }]);
  const cedh = T8.leseDecktypen(`<div>3012 decks</div><a href=archetype?a=1&f=cEDH>Kinnan, Bonder Prodigy</a></div><div>85 <span class=O14>&permil;</span></div>`);
  assert.deepEqual(cedh, { typen: [{ a: "1", n: "Kinnan, Bonder Prodigy", w: 0.085, g: null }], decks: 3012 });
  const zeilen = T8.leseDeckzeilen(`<tr class=hover_tr> <td><input></td> <td><a href=/event?e=5&d=77&f=MO>Boros</a></td> <td><a class=player href=/search?player=X>X</a></td>
    <td><a href=/event?e=5&f=MO>Challenge 32</a></td> <td><img src=/graph/star.png><img src=/graph/star.png></td> <td>5-8</td> <td>23/12/26</td> </tr>`);
  assert.deepEqual(zeilen, [{ e: 5, d: 77, t: "Challenge 32", s: 2, p: "5-8", dat: "2026-12-23" }]);
});

test("MTGTop8: Auswahl der Beispieldecks und Textlisten", () => {
  const d = (n, s, p, dat) => ({ d: n, s, p, dat });
  assert.deepEqual(T8.besteDecks([d(1, 1, "1", "2026-12-20"), d(2, 3, "5-8", "2026-12-01"), d(3, 3, "2", "2026-11-01")], 2).map((x) => x.d), [3, 2]);
  assert.deepEqual(T8.leseDeckliste("4 Ragavan, Nimble Pilferer\r\n1 Fire/Ice\r\nSideboard\r\n2 Wear/Tear\r\n"), {
    l: [[4, "Ragavan, Nimble Pilferer"], [1, "Fire/Ice"]], sb: [[2, "Wear/Tear"]],
  });
  const finde = T8.namensSucher({ gruppen: [["Fire // Ice"], ["Fable of the Mirror-Breaker // Reflection of Kiki-Jiki"], ["Fire"]] });
  assert.equal(finde("Fire/Ice"), "Fire // Ice");
  assert.equal(finde("Fable of the Mirror-Breaker"), "Fable of the Mirror-Breaker // Reflection of Kiki-Jiki");
  assert.equal(finde("Fire"), "Fire");
  assert.equal(finde("Gibt es nicht"), null);
});

test("MTGTop8: Uebersicht eines anderen Formats wird erkannt", () => {
  const z = (decks, ...w) => ({ decks, typen: w.map((x, i) => ({ a: String(i), n: `T${i}`, w: x })) });
  assert.equal(T8.istKopie(z(3012, 0.1, 0.08), [undefined, z(3012, 0.1, 0.08)]), true);
  assert.equal(T8.istKopie(z(196, 0.1, 0.08), [z(3012, 0.1, 0.08)]), false);
  assert.equal(T8.istKopie(z(3012, 0.1, 0.07), [z(3012, 0.1, 0.08)]), false);
  assert.equal(T8.istKopie(z(5, 1), [z(5, 1)]), false); // ein einziger Decktyp beweist nichts
});

test("MTGTop8: die Kopie von gestern im Archiv verdraengt nicht das Original", async () => {
  // Beide Formate liefern dieselbe Uebersicht, im Archiv liegt sie noch unter Duel Commander
  const typ = (a, n, w) => `<a href=/archetype?a=${a}&meta=1&f=x>${n}</a></td><td> ${w} <span>&permil;</span></td>`;
  const uebersicht = `<div>3012 decks</div>${typ(1, "Kinnan", 103)}${typ(2, "Tymna", 85)}`;
  const hole = async (url) => {
    const f = /[?&]f=(\w+)/.exec(url)?.[1];
    const da = f === "cEDH" || f === "EDH";
    const text = url.includes("cEDH_decks") ? uebersicht : url.includes("format?") && da ? '<a href="?meta=7">Last 2 Months</a>' : "";
    return { daten: Buffer.from(text, "latin1") };
  };
  const gestern = { meta: "7", decks: 3012, stand: "2026-12-25", typen: [{ a: "1", n: "Kinnan", w: 0.103, g: null }, { a: "2", n: "Tymna", w: 0.085, g: null }] };
  const archiv = { formate: { EDH: { "2m": gestern } } };
  assert.equal(T8.davor(archiv.formate, "cEDH", "2m").length, 0);
  assert.deepEqual(T8.davor({ cEDH: { "2m": gestern } }, "EDH", "2m").filter(Boolean), [gestern]);
  const { formate } = await T8.lade(archiv, { katalog: { gruppen: [] }, heute: "2026-12-26", hoechstensAbrufe: 20, hole, abstand: 0 });
  assert.deepEqual(formate.map((f) => `${f.id}/${f.zeit} ${f.zahl}`), ["cEDH/2m 3012"]);
});

test("MTGTop8: Bei Commander steht der Kommandeur im Sideboard der Textliste", () => {
  const archiv = {
    formate: { cEDH: { "2m": { meta: "263", stand: "2026-12-26", decks: 10, typen: [{ a: "1", n: "Kinnan", w: 0.1, g: null }] } } },
    typen: { "cEDH|1": { stand: "2026-12-26", decks: [{ d: 7, e: 5, t: "T", p: "1", dat: "2026-12-20" }] } },
    decks: { 7: { l: [[1, "Sol Ring"]], sb: [[1, "Kinnan, Bonder Prodigy"]] } },
  };
  const { formate, decks } = T8.fuerApp(archiv, (n) => n);
  assert.equal(formate[0].liste[0].st, "S");
  assert.deepEqual(decks["cEDH|1"][0].k, ["Kinnan, Bonder Prodigy"]);
  assert.equal(decks["cEDH|1"][0].sb, undefined);
});

test("Playgroup: zu wenige Spiele zaehlen nicht, die Quote wird zur Mitte gezogen", () => {
  const c = (id, name, spiele, siege) => ({ id, name, game_played_count: spiele, game_win_count: siege, global_elo: 1500, pilot_count: 3, playgroup_url: `https://playgroup.gg/commanders/${id}` });
  const { liste, mittel } = PG.rangliste([c(1, "Viel", 10000, 4500), c(2, "Wenig", 100, 60), c(3, "Kaum", 20, 20), c(-2, "Guest Commander", 5000, 1), c(4, "Schwach", 5000, 1000), c(5, "Verzaehlt", 142, 143)]);
  assert.deepEqual(liste.map((x) => x.n), ["Wenig", "Viel", "Schwach"]);
  assert.ok(liste[0].w < 0.55 && liste[0].w > mittel);
  assert.equal(liste[1].st, "S");
  assert.equal(liste[2].st, "D");
});

test("Limitless: Karten auf Katalog-IDs, Listen je Decktyp", () => {
  const katalog = {
    sets: [["SV10", "Destined Rivals", "", 0, "DRI"], ["SWSH12", "Silver Tempest", "", 0, "SIT"], ["SWSH12TG", "Trainer Gallery", "", 0, "SIT:TG"]],
    karten: { SV10: [["007", 0]], SWSH12: [["139", 1]], SWSH12TG: [["TG01", 1]] },
    gruppen: [["Cynthia's Roselia"], ["Lugia VSTAR"]],
  };
  const finde = LT.kartenSucher(katalog);
  assert.equal(finde({ set: "DRI", number: "7", name: "x" }), "SV10-007");
  assert.equal(finde({ set: "SIT", number: "139", name: "x" }), "SWSH12-139");
  assert.equal(finde({ set: "???", number: "1", name: "Lugia VSTAR" }), "SWSH12-139");
  assert.equal(finde({ set: "???", number: "1", name: "Unbekannt" }), "Unbekannt");
  assert.deepEqual(LT.decklisteAus({ pokemon: [{ count: 2, set: "DRI", number: "7", name: "a" }, { count: 1, set: "DRI", number: "007", name: "a" }], energy: [] }, finde), [[3, "SV10-007"]]);
  assert.equal(LT.decklisteAus(null, finde), null);
  assert.ok(LT.DECK_RE.test("dragapult-ex"));
  assert.ok(!LT.DECK_RE.test("other"));
  const lorcana = LT.kartenSucher({ sets: [["S8", "Jafar", "", 0, ""]], karten: { S8: [["45", 0]] }, gruppen: [["X"]] });
  assert.equal(lorcana({ set: "008", number: "045", name: "y" }), "S8-45");
});

test("Limitless: Veraltete Turniere fallen heraus, Spielernamen kommen nirgends vor", async () => {
  const jetzt = Date.now();
  const tag = (n) => new Date(jetzt - n * 86400_000).toISOString();
  const liste = [1, 2, 3].map((n) => ({ id: `t${n}`, name: `Cup ${n}`, date: tag(n), format: "STANDARD", players: 70 }));
  const hole = async (p) => {
    if (p.startsWith("/tournaments?")) return [...liste, { id: "klein", name: "Mini", date: tag(1), format: "STANDARD", players: 8 }];
    if (p.endsWith("standings")) {
      return ["a", "b"].map((s, i) => ({ player: `geheim-${s}`, name: `Klarname ${s}`, placing: i + 1, deck: { id: `deck-${s}`, name: `Deck ${s}` }, decklist: { pokemon: [{ count: 4, set: "DRI", number: "7", name: "R" }] }, record: { wins: 1, losses: 0 } }));
    }
    return Array.from({ length: 20 }, () => ({ player1: "geheim-a", player2: "geheim-b", winner: "geheim-a" }));
  };
  const archiv = { turniere: { alt: { n: "Alt", d: "2020-01-01", s: "STANDARD", z: 99, l: {}, t: [], p: {}, b: [] } } };
  const katalog = { sets: [["SV10", "x", "", 0, "DRI"]], karten: { SV10: [["007", 0]] }, gruppen: [["R"]] };
  const r = await LT.lade(archiv, { spiel: "pkm", katalog, heute: new Date(jetzt).toISOString().slice(0, 10), hole });
  assert.deepEqual(Object.keys(archiv.turniere).sort(), ["t1", "t2", "t3"]);
  assert.equal(r.formate.length, 1);
  assert.deepEqual(r.formate[0].liste.map((x) => [x.n, x.s, x.v]), [["Deck a", 60, 0], ["Deck b", 0, 60]]);
  assert.deepEqual(r.decks["STANDARD|deck-a"][0].l, [[4, "SV10-007"]]);
  assert.ok(!/geheim|Klarname/.test(JSON.stringify([archiv, r])));
});

test("Precons: Karten zusammenfassen, Doppelausgaben weglassen", () => {
  const k = (n, id, count = 1) => ({ count, number: n, setCode: "TRC", identifiers: { scryfallId: id } });
  const d = PC.verdichte(
    { name: "Fleet", code: "TRC", releaseDate: "2026-11-01", type: "Commander Deck", commander: [k("1", "a")], mainBoard: [k("2", "b", 3), k("2", "b"), k("9", "unbekannt")], sideBoard: [] },
    new Map([["a", "TRC-1"], ["b", "TRC-2"]]),
  );
  assert.deepEqual(d, { n: "Fleet", s: "TRC", d: "2026-11-01", a: "Commander", k: ["TRC-1"], l: [[4, "TRC-2"], [1, "TRC-9"]] });
  const l = PC.ohneDoppelte([
    { name: "Fleet", type: "Commander Deck", releaseDate: "2026-11-01" },
    { name: "Fleet Collector's Edition", type: "Commander Deck", releaseDate: "2026-11-01" },
    { name: "Andere", type: "Commander Deck", releaseDate: "2026-11-01" },
  ]);
  assert.deepEqual(l.map((x) => x.name), ["Fleet", "Andere"]);
});

test("Verlauf: Kein Dateiname ist unter Windows reserviert, Sets ohne Preis bleiben", () => {
  const wurzel = fs.mkdtempSync(path.join(os.tmpdir(), "verlauf-"));
  try {
    const alt = path.join(wurzel, "alt"), neu = path.join(wurzel, "neu");
    G.schreibeVerlauf(alt, path.join(wurzel, "keiner"), "2026-12-25", { "CON-1": 2, "S1-1": 1 }, 50);
    assert.deepEqual(fs.readdirSync(alt).sort(), ["set-CON.json", "set-S1.json"]);
    G.schreibeVerlauf(neu, alt, "2026-12-26", { "CON-1": 3 }, 50);
    assert.deepEqual(G.leseJson(path.join(neu, "set-CON.json")), { dates: ["2026-12-25", "2026-12-26"], prices: { "CON-1": [200, 300] } });
    assert.ok(fs.existsSync(path.join(neu, "set-S1.json")));
  } finally {
    fs.rmSync(wurzel, { recursive: true, force: true });
  }
  assert.equal(G.setDerDatei("fremd.json"), null);
});

test("Lauf: Ohne die Datei mit den deutschen Namen gelten die bisherigen", () => {
  const k = lauf.mitAltenNamen({ gruppen: [["Sol Ring", 0], ["Island", "Insel"], ["Neu", 0]] }, { gruppen: [["Sol Ring", "Sonnenring"], ["Island", "Eiland"]] });
  assert.deepEqual(k.gruppen.map((g) => g[1]), ["Sonnenring", "Insel", 0]);
  assert.deepEqual(lauf.mitAltenNamen({ gruppen: [["A", 0]] }, null).gruppen, [["A", 0]]);
});

test("Ausfall einer Ranglisten-Quelle: gemeldet, und der alte Stand bleibt", async () => {
  const heute = new Date().toISOString().slice(0, 10);
  const kaputt = async () => {
    throw new Error("fetch failed (ETIMEDOUT)");
  };
  const katalog = { sets: [], gruppen: [], karten: {} };
  G.ausfaelle.length = 0;
  try {
    const turnier = { d: heute, s: "STANDARD", b: [] };
    const lt = { turniere: { t1: turnier }, namen: {} };
    await LT.lade(lt, { spiel: "lor", katalog, heute, hole: kaputt }).catch(() => {});
    assert.deepEqual(lt.turniere.t1, turnier);
    const t8 = { formate: { MO: { "2m": { meta: "1", typen: [{ a: "7", n: "Boros", w: 0.1, g: "AGGRO" }], decks: 5, stand: heute } } } };
    await T8.lade(t8, { katalog, heute, hole: kaputt, abstand: 0 });
    assert.equal(t8.formate.MO["2m"].decks, 5);
    assert.equal(G.ausfaelle.filter((x) => x.startsWith("Limitless: fetch failed")).length, 1);
    assert.ok(G.ausfaelle.some((x) => x.startsWith("MTGTop8 Modern: fetch failed")));
    assert.ok(G.ausfaelle.some((x) => x.startsWith("MTGTop8 Decklisten: fetch failed")));
    // Die eigene Obergrenze ist kein Ausfall
    G.ausfaelle.length = 0;
    await T8.lade(t8, { katalog, heute, hoechstensAbrufe: 0, hole: kaputt, abstand: 0 });
    assert.deepEqual(G.ausfaelle.filter((x) => /Decklisten/.test(x)), []);
  } finally {
    G.ausfaelle.length = 0;
  }
});

test("Abruf: Der Grund eines Verbindungsfehlers steht in der Meldung", async () => {
  // Port 1 auf diesem Rechner: Dort hoert niemand
  await assert.rejects(G.hole("http://127.0.0.1:1/x", { versuche: 1 }), /\(.+\) bei 127\.0\.0\.1/);
});

test("Lauf: Was heute fehlt, kommt aus dem letzten Stand; das Verzeichnis nennt Pruefsummen", () => {
  const wurzel = fs.mkdtempSync(path.join(os.tmpdir(), "spiele-"));
  try {
    const alt = path.join(wurzel, "alt", "lor"), neu = path.join(wurzel, "neu", "lor");
    G.schreibeGz(path.join(alt, "katalog.json.gz"), { alt: true });
    G.schreibeGz(path.join(alt, "meta.json.gz"), { stand: "alt" });
    fs.mkdirSync(path.join(alt, "verlauf"), { recursive: true });
    fs.writeFileSync(path.join(alt, "verlauf", "set-S1.json"), "{}");
    G.schreibeGz(path.join(neu, "katalog.json.gz"), { neu: true });
    lauf.ergaenze(neu, alt);
    assert.deepEqual(G.leseGz(path.join(neu, "katalog.json.gz")), { neu: true });
    assert.deepEqual(G.leseGz(path.join(neu, "meta.json.gz")), { stand: "alt" });
    const v = lauf.verzeichnis(path.join(wurzel, "neu"));
    assert.deepEqual(Object.keys(v.spiele), ["lor"]);
    assert.deepEqual(Object.keys(v.spiele.lor.dateien), ["katalog", "meta"]);
    assert.match(v.spiele.lor.dateien.katalog.sha, /^[0-9a-f]{16}$/);
    assert.deepEqual(v.spiele.lor.verlauf, ["S1"]);
  } finally {
    fs.rmSync(wurzel, { recursive: true, force: true });
  }
  assert.throws(() => lauf.argumente(["--spiele", "mtg"]), /--ziel/);
});
