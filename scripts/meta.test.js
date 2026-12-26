// Prueft die Ranglisten-Rechnung und das Einlesen der Turnierquellen - ohne Netz.
// Ausfuehren: npm run test:data

const test = require("node:test");
const assert = require("node:assert/strict");
const M = require("./meta");
const D = require("./fetch-decks");
const { leseLimit, auswahl } = require("./fetch-meta");

test("Set aus Turnier- und Seitennamen", () => {
  const faelle = {
    "[OP18] ChinoizeCup #153 WEDNESDAY": "OP18",
    "english-eb05op18-the-dominance-of-god": "OP18",
    "op15-eb04-decks": "OP15",
    "op-14-eb-04": "OP14",
    "jp-op-05-deck-list": "OP05",
    "prb02-decks": "PRB02",
    "OP7 Locals": "OP07",
    "Weekly Top 8": null,
    "Gundam Cup": null,
    "SHOP18": null,
    "": null,
  };
  for (const [text, set] of Object.entries(faelle)) assert.equal(M.setAusName(text), set, text);
  assert.equal(M.setAusName(undefined), null);
});

test("Zwei Sets auf einer Seite: nur EB direkt vor OP", () => {
  assert.deepEqual(M.doppelSet("english-eb05op18-x"), { alt: "EB05", neu: "OP18" });
  assert.deepEqual(M.doppelSet("EB05+OP18"), { alt: "EB05", neu: "OP18" });
  assert.equal(M.doppelSet("op15-eb04"), null);
  assert.equal(M.doppelSet("eb-01"), null);
});

const deck = (date, ...ids) => ({ date, cards: ids.map((id) => ({ id, qty: 4 })) });

test("Doppelseite: neues Format ab dem ersten Tag mit neuen Karten", () => {
  const decks = [
    deck("11/20/2026", "OP18-001"),
    deck("11/18/2026", "OP01-001"), // nach der Grenze, ohne neue Karten: trotzdem neues Format
    deck("11/16/2026", "OP18-002"),
    deck("11/15/2026", "EB05-001"),
    deck("10/20/2026", "OP01-001"),
  ];
  assert.deepEqual(M.teileSets(decks, { alt: "EB05", neu: "OP18" }).map((d) => d.set), ["OP18", "OP18", "OP18", "EB05", "EB05"]);
});

test("Doppelseite: ein Tippfehler im Datum verschiebt die Grenze nicht", () => {
  const decks = [
    deck("11/20/2026", "OP18-001"),
    deck("11/16/2026", "OP18-002"),
    deck("10/25/2026", "OP01-001"),
    deck("1/16/2026", "OP18-003"), // falsches Datum, aber neue Karten
  ];
  assert.deepEqual(M.teileSets(decks, { alt: "EB05", neu: "OP18" }).map((d) => d.set), ["OP18", "OP18", "EB05", "OP18"]);
});

test("Doppelseite: ohne eine einzige neue Karte bleibt alles im alten Set", () => {
  assert.deepEqual(M.teileSets([deck("11/20/2026", "EB05-001"), deck(null, "OP01-001")], { alt: "EB05", neu: "OP18" }).map((d) => d.set), ["EB05", "EB05"]);
});

test("Platzierung und Punkte", () => {
  const faelle = { "1st (5-0)": 1, "2nd Place": 2, "T8 (6-1)": 8, "Top 16": 16, "3rd": 3, "NA (9-2)": null, "9-0": null, "": null };
  for (const [text, platz] of Object.entries(faelle)) assert.equal(M.platzAus(text), platz, text);
  assert.deepEqual([1, 2, 3, 4, 5, 8, 9, 16, 17, null].map(M.punkteFuer), [10, 7, 5, 5, 3, 3, 2, 2, 1, 1]);
});

test("Gewicht: Spielerzahl vor Turnierart", () => {
  assert.equal(M.gewicht("Regional", "PPG(1000 )"), 3);
  assert.equal(M.gewicht("Regional", "Laden(64)"), 1);
  assert.equal(M.gewicht("ChinoizeCup(128)", null), 2);
  assert.equal(M.gewicht("Treasure Cup", null), 3);
  assert.equal(M.gewicht("Store TC", null), 1);
  assert.equal(M.gewicht("Locals", null), 1);
  assert.equal(M.deckPunkte({ placement: "1st", tournament: "Regional", host: null }), 30);
});

// ------------------------------------------------------------------------- Limitless

const spieler = (player, id, placing, wins = 0, losses = 0) => ({ player, placing, deck: id ? { id, name: "x" } : {}, record: { wins, losses } });

test("Turnier verdichten: ohne Freilos, Spiegelduell, Unentschieden und Namen", () => {
  const t = M.verdichteTurnier(
    { name: "[OP18] Test", date: "2026-12-01T18:00:00Z" },
    [spieler("anna", "OP01-001", 1, 3, 0), spieler("ben", "OP02-001", 2, 2, 1), spieler("cem", "OP01-001", 3), spieler("dana", null, 4)],
    [
      { player1: "anna", player2: "ben", winner: "anna" },
      { player1: "ben", player2: "cem", winner: "ben" },
      { player1: "anna", player2: "cem", winner: "anna" }, // Spiegelduell
      { player1: "anna", winner: "anna" }, // Freilos
      { player1: "anna", player2: "ben", winner: 0 }, // unentschieden
      { player1: "dana", player2: "ben", winner: "dana" }, // Leader unbekannt
    ],
  );
  assert.deepEqual(t.p, { "OP01-001|OP02-001": [1, 1] });
  assert.deepEqual(t.l, { "OP01-001": [2, 1, 2], "OP02-001": [1, 2, 1] });
  assert.deepEqual(t.t, [[1, "OP01-001", 3, 0], [2, "OP02-001", 2, 1], [3, "OP01-001", 0, 0]]);
  assert.equal(t.o, 1);
  assert.equal(t.s, "OP18");
  assert.equal(t.d, "2026-12-01");
  assert.ok(!/anna|ben|cem|dana/.test(JSON.stringify(t)), "keine Spielernamen im Archiv");
});

const turnier = (s, d, l, p) => ({ n: `[${s}]`, d, s, z: Object.values(l).reduce((x, e) => x + e[0], 0), l, t: [], p });

test("Siegquote: viele Partien schlagen einen Zufallstreffer", () => {
  const r = M.ranglisteNachSiegquote([
    turnier("OP18", "2026-12-01", { "OP01-001": [100, 1, 5], "OP02-001": [100, 2, 3], "OP03-001": [1, 9, 0] }, {
      "OP01-001|OP02-001": [300, 200],
      "OP02-001|OP03-001": [0, 3],
    }),
  ]);
  assert.deepEqual(r.map((x) => [x.l, x.st]), [["OP01-001", "S"], ["OP02-001", "D"], ["OP03-001", null]]);
  assert.equal(r[0].s, 300);
  assert.equal(r[0].v, 200);
  assert.equal(r[0].e, 1);
  assert.equal(r[0].w, Number((330 / 560).toFixed(4)));
  assert.deepEqual(r[0].g, [["OP02-001", 300, 200]]);
  assert.deepEqual(r[2].g, [], "Duelle unter 5 Partien fehlen");
});

test("Siege und Niederlagen gleichen sich ueber alle Leader aus", () => {
  const r = M.ranglisteNachSiegquote([
    turnier("OP18", "2026-12-01", { "OP01-001": [5, 1, 1], "OP02-001": [5, 2, 1], "OP03-001": [5, 3, 1] }, {
      "OP01-001|OP02-001": [7, 4],
      "OP01-001|OP03-001": [2, 9],
      "OP02-001|OP03-001": [6, 6],
    }),
  ]);
  const summe = (k) => r.reduce((s, x) => s + x[k], 0);
  assert.equal(summe("s"), summe("v"));
  assert.ok(Math.abs(summe("a") - 1) < 0.001);
});

test("Sets: neuestes zuerst, zu kleine und namenlose fallen weg", () => {
  const l = { "OP01-001": [20, 1, 1] };
  const archiv = {
    a: turnier("OP17", "2026-10-01", l, {}), b: turnier("OP17", "2026-10-02", l, {}),
    c: turnier("OP18", "2026-12-01", l, {}), d: turnier("OP18", "2026-12-05", l, {}),
    e: turnier("EB05", "2026-11-01", l, {}),
    f: { ...turnier("OP18", "2026-12-06", {}, {}), s: null },
  };
  const s = M.limitlessSets(archiv, { minTurniere: 2 });
  assert.deepEqual(s.map((x) => [x.set, x.von, x.bis, x.turniere, x.spieler]), [
    ["OP18", "2026-12-01", "2026-12-05", 2, 40],
    ["OP17", "2026-10-01", "2026-10-02", 2, 40],
  ]);
  assert.deepEqual(s[0].liste.map((t) => t.id), ["d", "c"]);
});

test("Limitless: Kopfzeile und Auswahl", () => {
  assert.deepEqual(leseLimit('"50-in-5min"; r=49; t=300'), { rest: 49, sekunden: 300 });
  assert.equal(leseLimit(null), null);
  const jetzt = Date.parse("2026-12-26T12:00:00Z");
  const t = (id, mehr = {}) => ({ id, game: "OP", players: 40, name: "[OP18] X", date: "2026-12-20T18:00:00Z", ...mehr });
  const liste = [
    t("gut"),
    t("schonDa"),
    t("laeuft", { date: "2026-12-26T08:00:00Z" }),
    t("alt", { date: "2026-01-01T08:00:00Z" }),
    t("klein", { players: 15 }),
    t("ohneSet", { name: "Weekly" }),
    t("anderes", { game: "PTCG" }),
  ];
  assert.deepEqual(auswahl(liste, { schonDa: {} }, jetzt).map((x) => x.id), ["gut"]);
});

// ------------------------------------------------------------------- onepiecetopdecks

test("Seitenadresse: Format und Set", () => {
  const kurz = (u) => { const d = D.describe(u); return [d.format, d.set, d.doppelt?.alt ?? null]; };
  assert.deepEqual(kurz("https://x/deck-list/english-eb05op18-the-dominance/"), ["Englisch", "OP18", "EB05"]);
  assert.deepEqual(kurz("https://x/deck-list/japan-eb05op18-decks/"), ["Japanisch", "OP18", "EB05"]);
  assert.deepEqual(kurz("https://x/deck-list/jp-op-05-x/"), ["Japanisch", "OP05", null]);
  assert.deepEqual(kurz("https://x/deck-list/sonstiges/"), ["Englisch", "?", null]);
});

test("Auswahl: im neuesten Set bleiben mehr Listen", () => {
  const d = (set, i) => ({ name: "Zoro", set, format: "Englisch", i });
  const alle = [...Array(40).keys()].flatMap((i) => [d("OP18", i), d("OP17", i)]);
  const { auswahl: w, archetypen } = D.waehleAus(alle, { Englisch: "OP18" });
  assert.equal(archetypen, 2);
  assert.equal(w.filter((x) => x.set === "OP18").length, D.MAX_NEUESTES_SET);
  assert.equal(w.filter((x) => x.set === "OP17").length, D.MAX_JE_ARCHETYP);
});

test("Rangliste nach Platz: Figuren raus, neue Leader ohne Katalogeintrag bleiben", () => {
  const nicht = D.keineLeader([
    { baseId: "OP01-001", cardType: "LEADER" },
    { baseId: "OP01-016", cardType: "CHARACTER" },
  ]);
  const d = (leaderId, placement, tournament = "Locals", mehr = {}) => ({
    leaderId, placement, tournament, host: null, date: "12/1/2026", set: "OP18", format: "Englisch", ...mehr,
  });
  const listen = D.baueRanglisten(
    [
      d("OP01-001", "1st"), d("OP01-001", "T8"), d("ST38-001", "1st", "Regional"),
      d("OP01-016", "1st"), d(null, "1st"), d("OP01-001", "1st", "Locals", { set: "?" }),
      d("OP01-001", "1st", "Locals", { format: "Japanisch", date: "12/5/2026" }),
    ],
    nicht,
  );
  assert.deepEqual(listen.map((r) => [r.s, r.f, r.n]), [["OP18", "jp", 1], ["OP18", "en", 3]]);
  const en = listen[1];
  assert.deepEqual(en.r.map((x) => [x.l, x.p, x.e, x.t]), [["ST38-001", 30, 1, 1], ["OP01-001", 13, 1, 2]]);
  assert.equal(en.t, 2);
  assert.deepEqual([en.von, en.bis], ["2026-12-01", "2026-12-01"]);
});

test("Ausgelieferte Dateien: Ranglisten sind vollstaendig und in sich schluessig", () => {
  const fs = require("fs"), path = require("path");
  const lies = (n) => JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs", "data", n), "utf8"));
  const meta = lies("meta.json");
  assert.ok(meta.sets.length >= 1 && meta.sets.length <= 3);
  for (const s of meta.sets) {
    const gewertet = s.leader.filter((l) => l.st);
    assert.ok(gewertet.length >= 5, `${s.set}: kaum Leader mit Rang`);
    assert.ok(gewertet.every((l) => l.s + l.v >= meta.minPartien));
    assert.ok(gewertet.every((l, i) => i === 0 || gewertet[i - 1].w >= l.w), `${s.set}: nicht absteigend`);
    assert.equal(s.leader.findIndex((l) => !l.st) === -1 || s.leader.slice(gewertet.length).every((l) => !l.st), true);
    assert.equal(s.leader.reduce((x, l) => x + l.s - l.v, 0), 0, `${s.set}: Siege und Niederlagen ungleich`);
  }
  const decks = lies("decks.json");
  assert.ok(decks.ranglisten.length > 0, "decks.json ohne Ranglisten");
  assert.equal(decks.decks.filter((d) => d.s === "?").length, 0, "Decks ohne erkanntes Set");
});
