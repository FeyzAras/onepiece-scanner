// Fertig gekaufte Magic-Decks (Precons) aus MTGJSON (MIT-Lizenz).
//
// Eine offene Rangliste von Precons gibt es nicht: Playgroup.gg fuehrt eine, erlaubt aber das
// Auslesen nicht (die App verlinkt sie). Als Anhalt dient deshalb, wie gut der Kommandeur des
// Precons in allen Playgroup-Spielen abschneidet - das haengt die App an und sagt es dazu.

const G = require("./gemeinsam");

const BASIS = "https://mtgjson.com/api/v5";

/** MTGJSON-Art -> Gruppe in der App. Alles andere (Jumpstart, Online-Decks ...) bleibt weg. */
const ARTEN = {
  "Commander Deck": "Commander",
  "Brawl Deck": "Brawl",
  "Challenger Deck": "Challenger",
  "Pioneer Challenger Deck": "Challenger",
  "Event Deck": "Event Deck",
  "Modern Event Deck": "Event Deck",
  "Planeswalker Deck": "Planeswalker",
  "Starter Deck": "Starter",
  "Starter Kit": "Starter",
  "Duel Deck": "Duel Deck",
  "Intro Pack": "Intro Pack",
  "Theme Deck": "Theme Deck",
};

/** Eine Deck-Datei auf das Noetige verdichtet. [idVon]: scryfallId -> Karten-ID im Katalog. */
function verdichte(deck, idVon) {
  const liste = (karten) => {
    const je = new Map();
    for (const k of karten || []) {
      const id = idVon.get(k.identifiers?.scryfallId) || `${String(k.setCode).toUpperCase()}-${k.number}`;
      je.set(id, (je.get(id) || 0) + (k.count || 1));
    }
    return [...je].map(([id, n]) => [n, id]);
  };
  const kommandeure = liste(deck.commander).map(([, id]) => id);
  const seite = liste(deck.sideBoard);
  return {
    n: deck.name,
    s: String(deck.code).toUpperCase(),
    d: deck.releaseDate,
    a: ARTEN[deck.type],
    ...(kommandeure.length ? { k: kommandeure } : {}),
    l: liste(deck.mainBoard),
    ...(seite.length ? { sb: seite } : {}),
  };
}

/** Sondereditionen mit denselben Karten ("... Collector's Edition") nur einmal zeigen. */
function ohneDoppelte(liste) {
  const gesehen = new Set();
  return liste.filter((d) => {
    const stamm = d.name.replace(/\s*(?:\(?collector'?s edition\)?|\(?display commander\)?)\s*/i, " ").trim().toLowerCase();
    const k = `${d.type}|${stamm}|${String(d.releaseDate).slice(0, 4)}`;
    if (gesehen.has(k)) return false;
    gesehen.add(k);
    return true;
  });
}

/** [vorher]: {decks: {dateiname: verdichtet}} - ein Precon aendert sich nie, geholt wird nur Neues. */
async function lade(vorher, { katalog, hoechstens = 900 }) {
  const archiv = vorher?.decks ? vorher : { decks: {} };
  const idVon = new Map();
  for (const [code, karten] of Object.entries(katalog.karten)) for (const k of karten) idVon.set(k[3], `${code}-${k[0]}`);
  const alle = (await G.holeJson(`${BASIS}/DeckList.json`)).data.filter((d) => ARTEN[d.type]);
  // Die schlichte Fassung vor der Collector's Edition, Neues zuerst
  alle.sort((a, b) => a.name.length - b.name.length);
  const liste = ohneDoppelte(alle).sort((a, b) => String(b.releaseDate).localeCompare(String(a.releaseDate)) || a.name.localeCompare(b.name));
  const offen = liste.filter((d) => !archiv.decks[d.fileName]).slice(0, hoechstens);
  let i = 0;
  let fehler = 0;
  await Promise.all(
    [1, 2, 3, 4].map(async () => {
      while (i < offen.length && fehler < 5) {
        const d = offen[i++];
        try {
          const daten = (await G.holeJson(`${BASIS}/decks/${encodeURIComponent(d.fileName)}.json`)).data;
          archiv.decks[d.fileName] = verdichte({ ...daten, type: d.type }, idVon);
        } catch (e) {
          fehler++;
          console.log(`  Precon ${d.name}: ${e.message}`);
        }
        await G.sleep(50);
      }
    }),
  );
  if (fehler) G.ausfall(`Precons: ${fehler} Decks nicht geladen - neuer Versuch beim naechsten Lauf`);
  console.log(`  Precons: ${liste.length} Decks, ${offen.length} neu geholt`);
  const decks = liste.map((d) => archiv.decks[d.fileName]).filter(Boolean);
  return { archiv, decks };
}

module.exports = { ARTEN, verdichte, ohneDoppelte, lade };
