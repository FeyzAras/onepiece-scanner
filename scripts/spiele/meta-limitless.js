// Ranglisten und Decklisten aus den Online-Turnieren von Limitless (play.limitlesstcg.com) fuer
// Pokemon und Lorcana. Dieselbe Schnittstelle und dieselbe Rechnung wie bei One Piece
// (scripts/fetch-meta.js, scripts/meta.js): echte Siegquote aus allen Partien.
//
// Lorcana: Dort laeuft seit Ende 2025 kein groesseres Turnier mehr. Die App zeigt die Daten
// trotzdem, aber mit ihrem Datum. Fusion World: Limitless kennt weder Decktypen noch Listen.

const G = require("./gemeinsam");
const M = require("../meta");
const limitless = require("../fetch-meta");

const DECK_RE = /^(?!other$|unknown$)[a-z0-9][a-z0-9_-]*$/i;
const RUHE_STUNDEN = 8;

const SPIELE = {
  pkm: {
    game: "PTCG",
    formate: [
      { id: "STANDARD", name: "Standard", minSpieler: 64, tage: 45, hoechstensNeu: 40 },
      { id: "EXPANDED", name: "Expanded", minSpieler: 16, tage: 120, hoechstensNeu: 10 },
      { id: "GLC", name: "Gym Leader Challenge", minSpieler: 16, tage: 120, hoechstensNeu: 10 },
    ],
  },
  lor: {
    game: "LORCANA",
    formate: [{ id: "CONSTRUCTED", name: "Constructed", minSpieler: 24, tage: 800, hoechstensNeu: 10, minTurniere: 1, nurNeueste: 2 }],
  },
};

/** Limitless nennt Karten mit Set-Kuerzel und Nummer; gesucht ist die ID unseres Katalogs. */
function kartenSucher(katalog) {
  const setVon = new Map();
  for (const [code, , , , kuerzel] of katalog.sets) {
    // "SIT:TG" ist eine Teilmenge mit eigenem Kuerzel - das reine Kuerzel gehoert dem Hauptset
    for (const k of [kuerzel, code, code.replace(/^S/, "").padStart(3, "0")]) {
      if (k && !setVon.has(k.toUpperCase())) setVon.set(k.toUpperCase(), code);
    }
  }
  const nummer = (n) => String(n).toUpperCase().replace(/^([A-Z]*)0+(?=\d)/, "$1");
  const je = new Map();
  for (const [code, karten] of Object.entries(katalog.karten)) {
    for (const [nr] of karten) je.set(`${code}|${nummer(nr)}`, `${code}-${nr}`);
  }
  const jeName = new Map();
  for (const [code, karten] of Object.entries(katalog.karten)) {
    for (const [nr, g] of karten) {
      const name = katalog.gruppen[g][0].toLowerCase();
      if (!jeName.has(name)) jeName.set(name, `${code}-${nr}`);
    }
  }
  return (karte) => {
    const code = setVon.get(String(karte.set || "").toUpperCase());
    return (code && je.get(`${code}|${nummer(karte.number)}`)) || jeName.get(String(karte.name || "").toLowerCase()) || karte.name;
  };
}

/** {pokemon: [{count, set, number, name}], trainer: [...], ...} -> [[4, "DRI-104"], ...] */
function decklisteAus(roh, finde) {
  if (!roh || typeof roh !== "object") return null;
  const je = new Map();
  for (const teil of Object.values(roh)) {
    if (!Array.isArray(teil)) continue;
    for (const k of teil) {
      if (!(k?.count > 0) || !k.name) continue;
      const id = finde(k);
      je.set(id, (je.get(id) || 0) + k.count);
    }
  }
  return je.size ? [...je].map(([id, n]) => [n, id]) : null;
}

function verdichte(turnier, ergebnis, partien, finde) {
  const t = M.verdichteTurnier(turnier, ergebnis, partien, DECK_RE);
  t.s = turnier.format || "STANDARD";
  t.b = ergebnis
    .filter((s) => s.placing >= 1 && s.placing <= 8 && DECK_RE.test(s.deck?.id ?? ""))
    .sort((a, b) => a.placing - b.placing)
    .map((s) => [s.placing, s.deck.id, decklisteAus(s.decklist, finde)])
    .filter(([, , liste]) => liste);
  return t;
}

async function lade(archiv, { spiel, katalog, heute, hole = limitless.hole }) {
  const cfg = SPIELE[spiel];
  if (!cfg) return { formate: [], decks: {} };
  archiv.turniere ??= {};
  archiv.namen ??= {};
  const finde = kartenSucher(katalog);
  const jetzt = Date.parse(heute) + 86400_000;
  try {
    const liste = await hole(`/tournaments?game=${cfg.game}&limit=500`);
    for (const f of cfg.formate) {
      const neu = liste
        .filter((t) => {
          const start = Date.parse(t.date);
          return (t.format || "STANDARD") === f.id && t.players >= f.minSpieler && !(t.id in archiv.turniere) &&
            start < Date.now() - RUHE_STUNDEN * 3600_000 && start > jetzt - f.tage * 86400_000;
        })
        .sort((a, b) => b.date.localeCompare(a.date))
        .slice(0, f.nurNeueste ?? f.hoechstensNeu);
      for (const t of neu) {
        const ergebnis = await hole(`/tournaments/${t.id}/standings`);
        const partien = await hole(`/tournaments/${t.id}/pairings`);
        archiv.turniere[t.id] = verdichte(t, ergebnis, partien, finde);
        for (const s of ergebnis) if (s.deck?.name && DECK_RE.test(s.deck.id ?? "")) archiv.namen[s.deck.id] = s.deck.name;
      }
      console.log(`  Limitless ${f.name}: ${neu.length} neue Turniere`);
    }
  } catch (e) {
    G.ausfall(`Limitless: ${e.message} - bisheriger Stand bleibt`);
  }
  const laengste = Math.max(...cfg.formate.map((f) => f.tage));
  for (const [id, t] of Object.entries(archiv.turniere)) {
    if (jetzt - Date.parse(t.d) > laengste * 86400_000) delete archiv.turniere[id];
  }
  return fuerApp(archiv, cfg, jetzt);
}

function fuerApp(archiv, cfg, jetzt) {
  const formate = [];
  const decks = {};
  for (const f of cfg.formate) {
    const turniere = Object.entries(archiv.turniere)
      .map(([id, t]) => ({ id, ...t }))
      .filter((t) => t.s === f.id && jetzt - Date.parse(t.d) <= f.tage * 86400_000)
      .sort((a, b) => b.d.localeCompare(a.d) || a.id.localeCompare(b.id))
      .slice(0, f.nurNeueste ?? 1000);
    if (turniere.length < (f.minTurniere ?? 3)) continue;
    const name = (id) => archiv.namen[id] || id;
    const schluessel = (id) => `${f.id}|${id}`;
    formate.push({
      id: f.id,
      name: f.name,
      quelle: "limitless",
      art: "quote",
      zeit: "aktuell",
      zeitName: turniere.length === 1 ? "Letztes Turnier" : "Letzte Wochen",
      von: turniere.at(-1).d,
      bis: turniere[0].d,
      turniere: turniere.length,
      zahl: turniere.reduce((s, t) => s + t.z, 0),
      minPartien: M.MIN_PARTIEN,
      url: `https://play.limitlesstcg.com/tournaments/completed?game=${cfg.game}`,
      liste: M.ranglisteNachSiegquote(turniere).slice(0, 80).map((z) => ({
        r: schluessel(z.l),
        n: name(z.l),
        st: z.st,
        a: z.a,
        w: z.w,
        s: z.s,
        v: z.v,
        e: z.e,
        t: z.t,
        z: z.n,
        ...(z.g.length ? { g: z.g.map(([id, s, n]) => [name(id), s, n]) } : {}),
      })),
    });
    // Je Decktyp die drei besten Listen: guter Platz, grosses Turnier, dann das neueste
    const je = new Map();
    for (const t of turniere) {
      for (const [platz, id, liste] of t.b || []) {
        if (!je.has(id)) je.set(id, []);
        je.get(id).push({ platz, t, liste });
      }
    }
    for (const [id, alle] of je) {
      decks[schluessel(id)] = alle
        .sort((a, b) => a.platz - b.platz || b.t.z - a.t.z || b.t.d.localeCompare(a.t.d))
        .slice(0, 3)
        .map(({ platz, t, liste }) => ({
          t: t.n, p: String(platz), d: t.d, z: t.z,
          u: `https://play.limitlesstcg.com/tournament/${t.id}/standings`,
          l: liste,
        }));
    }
  }
  return { formate, decks };
}

module.exports = { SPIELE, DECK_RE, kartenSucher, decklisteAus, verdichte, fuerApp, lade };
