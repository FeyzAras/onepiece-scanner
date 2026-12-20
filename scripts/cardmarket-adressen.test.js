// Tests fuer die Adressen der Cardmarket-Produktseiten und die Tabelle der Ausgabeteile.
// Ausfuehren: npm run test:data  (node --test "scripts/*.test.js")
//
// Die Beispiele sind echten Faellen nachgebaut: Produktnummern, Namen und Preise wie im
// Cardmarket-Export vom 20.12.2026, Adressen wie in Suchtreffern und im Link des Nutzers.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const A = require("./cardmarket-adressen");
const { versionsEintrag } = require("./import-cardmarket-prices");

const NUTZER_LINK = "https://www.cardmarket.com/de/OnePiece/Products/Singles/The-Dominance-of-God/Loki-OP17-119-V2?sellerCountry=7";

/// Produkte und Preise aus einer kompakten Liste: [idProduct, idExpansion, name, preis]
function katalog(zeilen) {
  const products = zeilen.map(([idProduct, idExpansion, name]) => ({ idProduct, idExpansion, name }));
  const preise = new Map(zeilen.map(([id, , , preis]) => [id, preis ?? null]));
  return { products, preisVon: (id) => preise.get(id) ?? null };
}

test("Adressteil: jede Regel an einer echten Adresse belegt", () => {
  const faelle = [
    ["Monkey.D.Luffy (OP01-024)", "MonkeyDLuffy-OP01-024"],
    ['Eustass""Captain""Kid (OP05-074)', "EustassCaptainKid-OP05-074"],
    ["Kin´emon (OP02-025)", "Kinemon-OP02-025"],
    ["One, Two, Jango (OP03-039)", "One-Two-Jango-OP03-039"],
    ["Bell-mère (OP03-051)", "Bell-mere-OP03-051"],
    ["Starter Deck: Red/Black Sabo", "Starter-Deck-RedBlack-Sabo"],
    ["Ace & Sabo & Luffy (EB02-061)", "Ace-Sabo-Luffy-EB02-061"],
    ["Don!! (OP17 Luffy)", "Don-OP17-Luffy"],
    ["Tony Tony.Chopper (P-065)", "Tony-TonyChopper-P-065"],
    ["Ms. All Sunday (OP14-084)", "Ms-All-Sunday-OP14-084"],
    ["Mr.3(Galdino) (ST30-014)", "Mr3Galdino-ST30-014"],
    ["Demonic Aura Nine-Sword Style Asura Demon Nine Flash (OP07-036)", "Demonic-Aura-Nine-Sword-Style-Asura-Demon-Nine-Flash-OP07-036"],
    ["The World's Strongest Warriors", "The-Worlds-Strongest-Warriors"],
    ["The World’s Strongest Warriors", "The-Worlds-Strongest-Warriors"],
    ["The Best Vol.2", "The-Best-Vol2"],
  ];
  for (const [name, erwartet] of faelle) assert.equal(A.adressTeil(name), erwartet, name);
  for (const [, teil] of faelle) assert.match(teil, A.ADRESSTEIL_RE);
  assert.equal(A.adressTeil(""), "");
  assert.equal(A.adressTeil("  --  "), "");
});

test("V-Nummer: sicher nur, wenn das aelteste Produkt klar das guenstigste ist", () => {
  assert.equal(A.vNummerSicher([5]), true, "allein - keine Nummer noetig");
  assert.equal(A.vNummerSicher([14.83, 314.73]), true, "Loki in The Dominance of God");
  assert.equal(A.vNummerSicher([4.64, 39.52, 7897.46, 62.16, 12.59, 9.82]), true, "Luffy P-001, Grenzfall 4,64 <= 9,82/2");
  assert.equal(A.vNummerSicher([5, 9.99]), false, "knapp mehr als die Haelfte");
  assert.equal(A.vNummerSicher([29.83, 0.28]), false, "Kin´emon: aeltestes Produkt ist die Alt-Art");
  assert.equal(A.vNummerSicher([1, null]), false, "fehlender Preis");
  assert.equal(A.vNummerSicher([0, 5]), false, "Preis 0 zaehlt nicht");
});

test("Produktpfade: Loki ergibt genau die Adresse aus dem Link des Nutzers", () => {
  const { products, preisVon } = katalog([
    [904148, 6492, "Loki (OP17-119)", 7.88],
    [904149, 6492, "Loki (OP17-119)", 18.57],
    [923823, 6772, "Loki (OP17-119)", 14.83],
    [923824, 6772, "Loki (OP17-119)", 314.73],
  ]);
  const { pfade, kollisionen } = A.produktPfade(products, preisVon);
  assert.deepEqual(kollisionen, []);
  assert.deepEqual(pfade.get(923823), { karte: "Loki-OP17-119", v: 1 });
  assert.deepEqual(pfade.get(923824), { karte: "Loki-OP17-119", v: 2 });
  assert.deepEqual(pfade.get(904149), { karte: "Loki-OP17-119", v: 2 }, "jede Ausgabe zaehlt fuer sich");
  const z = A.zerlegeAdresse(NUTZER_LINK);
  assert.equal(A.produktTeil(pfade.get(923824)), `${z.karte}-V${z.v}`);
});

test("Produktpfade: sechs Versionen von Luffy P-001 in der Nummernfolge", () => {
  const { products, preisVon } = katalog([
    [786107, 5230, "Monkey.D.Luffy (P-001)", 12.59],
    [690375, 5230, "Monkey.D.Luffy (P-001)", 4.64],
    [873483, 5230, "Monkey.D.Luffy (P-001)", 9.82],
    [691232, 5230, "Monkey.D.Luffy (P-001)", 7897.46],
    [740388, 5230, "Monkey.D.Luffy (P-001)", 62.16],
    [691231, 5230, "Monkey.D.Luffy (P-001)", 39.52],
  ]);
  const { pfade } = A.produktPfade(products, preisVon);
  const v = (id) => pfade.get(id).v;
  assert.deepEqual([690375, 691231, 691232, 740388, 786107, 873483].map(v), [1, 2, 3, 4, 5, 6]);
  assert.equal(A.produktTeil(pfade.get(691232)), "MonkeyDLuffy-P-001-V3", "Suchtreffer: V3 ab 7.897 EUR");
});

test("Produktpfade: unsichere V-Nummer wird 0, eindeutige Namen bekommen keinen Zusatz", () => {
  const { products, preisVon } = katalog([
    [696569, 5263, "Kin´emon (OP02-025)", 29.83], // Alt-Art, aelter als der Normaldruck
    [700860, 5263, "Kin´emon (OP02-025)", 0.28],
    [111, 5263, "Nami (OP01-016)", 1],
    [112, 5263, "Nami (OP01-016)", null], // fehlender Preis
    [113, 5263, "Bell-mère (OP03-051)", null],
  ]);
  const { pfade } = A.produktPfade(products, preisVon);
  assert.deepEqual(pfade.get(700860), { karte: "Kinemon-OP02-025", v: 0 });
  assert.deepEqual(pfade.get(696569), { karte: "Kinemon-OP02-025", v: 0 });
  assert.equal(A.produktTeil(pfade.get(700860)), null, "nur Versions-Uebersicht");
  assert.equal(pfade.get(111).v, 0);
  assert.deepEqual(pfade.get(113), { karte: "Bell-mere-OP03-051" }, "allein: kein Zusatz, auch ohne Preis");
  assert.equal(A.produktTeil(pfade.get(113)), "Bell-mere-OP03-051");
  assert.equal(A.produktTeil(undefined), null);
});

test("Produktpfade: verschiedene Namen mit gleichem Kartenteil bekommen keinen Pfad", () => {
  // Cardmarket schreibt beides: "Kin´emon" und "Kin'emon" - die Adresse waere dieselbe
  const { products, preisVon } = katalog([
    [1, 5263, "Kin´emon (OP02-025)", 1],
    [2, 5263, "Kin'emon (OP02-025)", 2],
    [3, 5483, "Kin´emon (OP02-025)", 3],
  ]);
  const { pfade, kollisionen } = A.produktPfade(products, preisVon);
  assert.equal(pfade.has(1), false);
  assert.equal(pfade.has(2), false);
  assert.deepEqual(pfade.get(3), { karte: "Kinemon-OP02-025" }, "andere Ausgabe ist nicht betroffen");
  assert.deepEqual(kollisionen.map((k) => k.idProduct).sort(), [1, 2]);
  assert.notEqual(A.adressTeil("Tony Tony.Chopper"), A.adressTeil("Tony Tony Chopper"), "Punkt und Leerzeichen trennen verschieden");
});

test("Adressen zerlegen", () => {
  assert.deepEqual(A.zerlegeAdresse(NUTZER_LINK), { ausgabe: "The-Dominance-of-God", karte: "Loki-OP17-119", v: 2, idExpansion: null });
  assert.deepEqual(A.zerlegeAdresse("https://www.cardmarket.com/en/OnePiece/Products/Singles/OP17/Charlotte-Katakuri-OP17-103"), { ausgabe: "OP17", karte: "Charlotte-Katakuri-OP17-103", v: undefined, idExpansion: null });
  assert.deepEqual(A.zerlegeAdresse("https://www.cardmarket.com/en/OnePiece/Expansions/OP16"), { ausgabe: "OP16", karte: null, v: undefined, idExpansion: null });
  assert.deepEqual(A.zerlegeAdresse("https://www.cardmarket.com/en/OnePiece/Cards/Nami-OP01-016/Versions"), { ausgabe: null, karte: "Nami-OP01-016", v: undefined, idExpansion: null });
  assert.equal(A.zerlegeAdresse("https://www.cardmarket.com/en/OnePiece/Products/Singles/Romance-Dawn?idCategory=1621&idExpansion=5229").idExpansion, 5229);
  assert.equal(A.zerlegeAdresse("https://www.cardmarket.com/en/Magic/Products/Singles/Alpha/Black-Lotus"), null);
  assert.equal(A.zerlegeAdresse("https://example.com/de/OnePiece/Products/Singles/OP17/X"), null);
  assert.equal(A.zerlegeAdresse("kein Link"), null);
  assert.equal(A.zerlegeAdresse("https://www.cardmarket.com/en/OnePiece/Users/jemand/Offers/Singles"), null);
});

/// Kleiner Katalog fuer die Zuordnung von Ausgabeteilen: echte Ausgaben, vereinfachte Produkte.
function ausgabenKatalog() {
  const labels = new Map([
    [6492, "The World's Strongest Warriors"],
    [6723, "The World's Strongest Warriors (Asia Region Legal)"],
    [6707, "4th Anniversary Tournament Pack - OP17"],
    [5229, "Romance Dawn"],
    [5484, "Romance Dawn (Non-English)"],
    [5624, "Romance Dawn (Pre-Errata)"],
    [5244, "DON-Sammlung"],
    [6560, "Starter (Asia Region Legal)"],
    [6608, "Starter · Nr. 6608"],
  ]);
  let id = 0;
  const p = (idExpansion, name, anzahl = 1) => Array.from({ length: anzahl }, () => ({ idProduct: ++id, idExpansion, name }));
  const products = [
    // OP17: Katakuri heute zweimal in 6492 - alte Suchtreffer kennen die Adresse ohne Zusatz
    ...p(6492, "Charlotte Katakuri (OP17-103)", 2),
    ...p(6723, "Charlotte Katakuri (OP17-103)"),
    ...p(6707, "Charlotte Katakuri (OP17-103)"),
    ...p(6492, "Roronoa Zoro (OP17-035)"),
    ...p(6723, "Roronoa Zoro (OP17-035)"),
    ...p(6707, "Roronoa Zoro (OP17-035)"),
    ...p(6492, "Shanks (OP17-022)", 3),
    ...p(6723, "Shanks (OP17-022)", 3),
    ...p(6492, "Shanks (OP13-028)"),
    ...p(6723, "Shanks (OP13-028)"),
    // Romance Dawn: englisch, die umbenannte japanische Ausgabe und Pre-Errata
    ...p(5229, "Monkey.D.Luffy (OP01-024)", 2),
    ...p(5484, "Monkey.D.Luffy (OP01-024)", 2),
    ...p(5624, "Monkey.D.Luffy (OP01-024)", 2),
    ...Array.from({ length: 10 }, (_, i) => [...p(5229, `Karte${i} (OP01-1${i}0)`), ...p(5484, `Karte${i} (OP01-1${i}0)`)]).flat(),
    ...p(5244, "DON", 2),
    // ST30: englisch und Asia
    ...p(6608, "Luffy & Ace (ST30-001)", 2),
    ...p(6560, "Luffy & Ace (ST30-001)", 2),
  ];
  return { labels, gruppen: A.gruppenGroessen(products) };
}
const CM = "https://www.cardmarket.com/en/OnePiece";

test("Ausgabe zuordnen: alte Adresse ohne V-Zusatz trifft nicht die falsche Ausgabe", () => {
  const { labels, gruppen } = ausgabenKatalog();
  const katakuri = A.zerlegeAdresse(`${CM}/Products/Singles/OP17/Charlotte-Katakuri-OP17-103`);
  assert.equal(A.produktPasstZurAusgabe(katakuri, 6492, gruppen), true, "heute V1/V2, die alte Adresse zaehlt trotzdem");
  assert.equal(A.produktPasstZurAusgabe(A.zerlegeAdresse(`${CM}/Products/Singles/OP17/Shanks-OP17-022-V4`), 6492, gruppen), false);

  const r = A.ordneAusgabeZu({
    adressen: [`${CM}/Products/Singles/OP17/Charlotte-Katakuri-OP17-103`, `${CM}/Products/Singles/OP17/Shanks-OP17-022-V1`, `${CM}/Products/Singles/OP17/Shanks-OP13-028`],
    gruppen,
    labels,
  });
  assert.deepEqual(r.kandidaten, [6492, 6723]);
  assert.equal(r.id, 6492, "Pfad ohne Zusatz: die Asia-Ausgabe scheidet aus");
  assert.equal(r.grund, "Z");
});

test("Ausgabe zuordnen: idExpansion im Link, Name, Japanese-Regel, Seitentitel", () => {
  const { labels, gruppen } = ausgabenKatalog();
  const a = A.ordneAusgabeZu({ adressen: [`${CM}/Products/Singles/Romance-Dawn?idCategory=1621&idExpansion=5229`], gruppen, labels });
  assert.deepEqual([a.id, a.grund], [5229, "A"]);

  // Passt zu 5229, 5484, 5624. Ohne Zusatz im Pfad faellt 5484 weg, der Name trennt 5229 von Pre-Errata.
  const n = A.ordneAusgabeZu({ adressen: [`${CM}/Products/Singles/Romance-Dawn/MonkeyDLuffy-OP01-024-V2`], gruppen, labels });
  assert.deepEqual([n.id, n.grund], [5229, "N"]);

  // Der Zusatz schliesst englische Namen nicht aus - hier entscheidet die Japanese-Regel beim Namen
  const j = A.ordneAusgabeZu({ adressen: [`${CM}/Products/Singles/Romance-Dawn-Japanese/MonkeyDLuffy-OP01-024-V1`], gruppen, labels });
  assert.deepEqual([j.id, j.grund], [5484, "N"]);
  assert.equal(A.nameTrifft("Romance Dawn (Non-English)", "Romance-Dawn-Japanese"), true);
  assert.equal(A.nameTrifft("Ultimate Deck: The Three Brothers (Japanese)", "Ultra-Deck-The-Three-Brothers-Japanese", ["Ultimate Deck: The Three Brothers (Non-English) Singles"]), true);
  assert.equal(A.nameTrifft("The Time of Battle", "OP16", ["The Time of Battle"]), true);
  assert.equal(A.nameTrifft("The Time of Battle (Asia Region Legal)", "OP16", ["The Time of Battle"]), false);

  const t = A.ordneAusgabeZu({ adressen: [`${CM}/Expansions/OP17`], gruppen, labels, titel: ["The World’s Strongest Warriors"] });
  assert.deepEqual([t.id, t.grund], [6492, "N"], "Seite ohne Produkt: der Titel entscheidet");
  const ohneTitel = A.ordneAusgabeZu({ adressen: [`${CM}/Expansions/OP17`], gruppen, labels });
  assert.equal(ohneTitel.id, null);
});

test("Ausgabe zuordnen: Zusatz-Regel nur in eine Richtung", () => {
  assert.equal(A.zusatzPasst("Starter (Asia Region Legal)", "Starter-Deck-EX-Luffy-Ace"), false);
  assert.equal(A.zusatzPasst("Starter (Asia Region Legal)", "Starter-Deck-EX-Luffy-Ace-Asia-Region-Legal"), true);
  assert.equal(A.zusatzPasst("Romance Dawn (Non-English)", "Romance-Dawn-Japanese"), true);
  assert.equal(A.zusatzPasst("Romance Dawn (Non-English)", "Romance-Dawn"), false);
  assert.equal(A.zusatzPasst("Promo-Sammlung · Nr. 5510", "Unnumbered-Promos-Japanese"), true, "Behelfsname ohne Zusatz wird nicht ausgeschlossen");

  const { labels, gruppen } = ausgabenKatalog();
  const r = A.ordneAusgabeZu({ adressen: [`${CM}/Products/Singles/Starter-Deck-EX-Luffy-Ace/Luffy-Ace-ST30-001-V2`], gruppen, labels });
  assert.deepEqual([r.id, r.grund], [6608, "Z"]);
});

test("Ausgabe zuordnen: Ausschluss erst ab zwei Produkt-Adressen", () => {
  const { labels, gruppen } = ausgabenKatalog();
  const vergeben = new Map([[6492, "OP17"], [6723, "The-Worlds-Strongest-Warriors-Asia-Region-Legal"]]);
  const promo = (teil) => `${CM}/Products/Singles/Promos-The-Worlds-Strongest-Warriors/${teil}`;
  const eine = A.ordneAusgabeZu({ adressen: [promo("Charlotte-Katakuri-OP17-103")], gruppen, labels, vergeben });
  assert.equal(eine.id, null, "eine einzelne Adresse genuegt nicht");
  const zwei = A.ordneAusgabeZu({ adressen: [promo("Charlotte-Katakuri-OP17-103"), promo("Roronoa-Zoro-OP17-035")], gruppen, labels, vergeben });
  assert.deepEqual([zwei.id, zwei.grund], [6707, "X"]);
  const ohneVergabe = A.ordneAusgabeZu({ adressen: [promo("Charlotte-Katakuri-OP17-103"), promo("Roronoa-Zoro-OP17-035")], gruppen, labels });
  assert.equal(ohneVergabe.id, null, "ohne belegte Nachbarn bleiben 6492 und 6707");
});

test("Ausgabe zuordnen: Mehrheit gegen eine alte Adresse, aber nicht bei Gleichstand", () => {
  const { labels, gruppen } = ausgabenKatalog();
  const karte = (i) => `${CM}/Products/Singles/Romance-Dawn/Karte${i}-OP01-1${i}0`;
  const don = `${CM}/Products/Singles/Romance-Dawn/DON`;
  const r = A.ordneAusgabeZu({ adressen: [...Array.from({ length: 10 }, (_, i) => karte(i)), don], gruppen, labels });
  assert.equal(r.id, 5229, "eine von elf weicht ab (DON zog in eine eigene Ausgabe)");
  assert.equal(r.abweichend.length, 1);
  const halb = A.ordneAusgabeZu({ adressen: [karte(0), don], gruppen, labels });
  assert.equal(halb.id, null, "eine von zwei weicht ab - nicht eindeutig");
  const zweiPfade = A.ordneAusgabeZu({ adressen: [karte(0), `${CM}/Products/Singles/OP17/Shanks-OP13-028`], gruppen, labels });
  assert.equal(zweiPfade.id, null, "verschiedene Ausgabe-Pfade werden nicht gemischt");
});

test("Tabelle laden: unbrauchbare Zeilen fallen weg und werden genannt", () => {
  const datei = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "cm-tabelle-")), "t.json");
  const beleg = (pfad) => [`https://www.cardmarket.com/en/OnePiece/Products/Singles/${pfad}`];
  fs.writeFileSync(datei, JSON.stringify({
    ausgaben: {
      6772: { pfad: "The-Dominance-of-God", grund: "N", belege: [NUTZER_LINK] },
      5595: { pfad: "Ultimate-Deck-The-Three-Brothers", grund: "A", titel: "Ultra Deck: The Three Brothers Singles", name: "Ultra Deck: The Three Brothers", belege: beleg("Ultimate-Deck-The-Three-Brothers") },
      1: { pfad: "Boese/../Pfad", belege: beleg("x") },
      2: { pfad: "Ohne-Beleg", belege: [] },
      3: { pfad: "Fremder-Beleg", belege: ["https://example.com/OnePiece/Products/Singles/Fremder-Beleg"] },
      4: { pfad: "Anderer-Pfad", belege: beleg("Nicht-Dieser") },
      // Zahlenschluessel kommen aufsteigend: 9999 nach 6772, also ist 9999 die doppelte Zeile
      9999: { pfad: "The-Dominance-of-God", belege: [NUTZER_LINK] },
      abc: { pfad: "X", belege: beleg("X") },
    },
  }));
  const { tabelle, fehler } = A.ladeAusgabenTabelle(datei);
  assert.deepEqual([...tabelle.keys()].sort(), [5595, 6772]);
  assert.equal(tabelle.get(5595).name, "Ultra Deck: The Three Brothers");
  assert.equal(tabelle.get(6772).name, null);
  assert.equal(fehler.length, 6);
  assert.match(fehler.join("\n"), /denselben Pfad The-Dominance-of-God/);

  fs.writeFileSync(datei, "{ kaputt");
  assert.equal(A.ladeAusgabenTabelle(datei).tabelle.size, 0);
  assert.equal(A.ladeAusgabenTabelle(datei).fehler.length, 1);
});

test("Die gepflegte Tabelle ist fehlerfrei und enthaelt den Link des Nutzers", () => {
  const { tabelle, fehler } = A.ladeAusgabenTabelle();
  assert.deepEqual(fehler, []);
  assert.ok(tabelle.size >= 60, `nur ${tabelle.size} Zeilen`);
  assert.equal(tabelle.get(6772).pfad, "The-Dominance-of-God");
  assert.ok(tabelle.get(6772).belege.includes(NUTZER_LINK));
  for (const [id, e] of tabelle) assert.match(e.grund || "", /^[AEZNX]$/, `Ausgabe ${id}: grund`);
});

test("Versionseintrag: Adressteile hinten, aeltere Apps lesen die ersten Stellen wie bisher", () => {
  const motive = new Map([[923824, [3]]]);
  const pfade = new Map([
    [923824, { karte: "Loki-OP17-119", v: 2 }],
    [700860, { karte: "Kinemon-OP02-025", v: 0 }],
    [113, { karte: "Bell-mere-OP03-051" }],
  ]);
  assert.deepEqual(versionsEintrag({ idProduct: 923824, idExpansion: 6772, amount: 314.73 }, motive, pfade), [923824, 6772, 31473, [3], "Loki-OP17-119", 2]);
  assert.deepEqual(versionsEintrag({ idProduct: 700860, idExpansion: 5263, amount: 0.28 }, new Map(), pfade), [700860, 5263, 28, [], "Kinemon-OP02-025", 0]);
  assert.deepEqual(versionsEintrag({ idProduct: 113, idExpansion: 5364, amount: 1 }, new Map(), pfade), [113, 5364, 100, [], "Bell-mere-OP03-051"]);
  assert.deepEqual(versionsEintrag({ idProduct: 9, idExpansion: 1, amount: 2 }, motive, pfade), [9, 1, 200], "ohne Pfad wie bisher");
  assert.deepEqual(versionsEintrag({ idProduct: 923824, idExpansion: 6772, amount: 314.73 }, motive), [923824, 6772, 31473, [3]]);
});

const DATA = path.join(__dirname, "..", "data");
const mitDaten = fs.existsSync(path.join(DATA, "cm_products_18.json")) && fs.existsSync(path.join(DATA, "cm_prices_18.json"));

test("Echte Daten: Tabelle passt zum Katalog, Loki fuehrt auf den Link des Nutzers", { skip: !mitDaten && "Export-Dateien fehlen (node scripts/fetch-cardmarket.js)" }, () => {
  const Z = require("./cardmarket-zuordnung");
  const { pickPrice } = require("./import-cardmarket-prices");
  const lies = (f) => JSON.parse(fs.readFileSync(path.join(DATA, f), "utf8").replace(/^\uFEFF/, ""));
  const products = lies("cm_products_18.json").products;
  const preise = new Map(lies("cm_prices_18.json").priceGuides.map((p) => [p.idProduct, p]));
  const nonsingles = fs.existsSync(path.join(DATA, "cm_nonsingles_18.json")) ? lies("cm_nonsingles_18.json").products : [];
  const labels = new Map([...Z.ausgabenBenennen(products, nonsingles)].map(([id, a]) => [id, a.label]));

  const { tabelle } = A.ladeAusgabenTabelle();
  assert.deepEqual(A.pruefeTabelle(tabelle, { gruppen: A.gruppenGroessen(products), labels }), []);

  const { pfade } = A.produktPfade(products, (id) => pickPrice(preise.get(id))?.amount ?? null);
  const loki = pfade.get(923824);
  if (loki) {
    const url = `https://www.cardmarket.com/de/OnePiece/Products/Singles/${tabelle.get(6772).pfad}/${A.produktTeil(loki)}?sellerCountry=7`;
    assert.equal(url, NUTZER_LINK);
  }
});
