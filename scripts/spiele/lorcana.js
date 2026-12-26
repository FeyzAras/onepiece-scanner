// Disney Lorcana - Katalog und Preise.
//
// Karten: LorcanaJSON (MIT-Lizenz), englisch mit deutschen Namen. Nennt zu fast jeder Karte
//         Cardmarkets Produktnummer und die genaue Adresse der Produktseite.
// Preise: Cardmarkets eigene Tagesdatei.

const G = require("./gemeinsam");

const FORMATE = ["core", "infinity"];
const FLAG = { tinte: 1 };
const FARBE = { Amber: "A", Amethyst: "Y", Emerald: "E", Ruby: "R", Sapphire: "S", Steel: "T" };

/** "101/204 • EN • 1" -> {nr: "101", von: "204", set: "1"}. Promos: "1/P1 • EN • 1". */
function leseKennung(kennung) {
  const m = /^(\d+[a-zA-Z]?)\s*(?:\/\s*(\w+)|TFC)?\s*•\s*\w+\s*•\s*(\S+)$/.exec(String(kennung || "").trim());
  return m ? { nr: m[1], von: m[2] || "", set: m[3] } : null;
}

/** Set-Kuerzel und Nummer der App: "S1"/"101", Promos nach ihrem Aufdruck "P1"/"1". */
function kennungFuer(c) {
  const k = leseKennung(c.fullIdentifier);
  const nr = `${c.number}${c.variant || ""}`;
  if (k && /[A-Z]/i.test(k.von)) return { code: k.von.toUpperCase(), nr: k.nr };
  return { code: /^\d+$/.test(c.setCode) ? `S${c.setCode}` : String(c.setCode).toUpperCase(), nr };
}

function typVon(c) {
  const lied = (c.subtypes || []).includes("Song");
  return [[c.type, ...(c.subtypes || [])].join(" · "), lied ? "SONG" : String(c.type).toUpperCase()];
}

function hoechstzahl(c) {
  const m = /(?:up to (\d+) copies|any number of cards named)/i.exec(String(c.fullText || "").replace(/\s+/g, " "));
  return m ? Number(m[1] || 99) : 0;
}

/** ".../Products/Singles/The-First-Chapter/Dr-Faciliers-Cards?language=1" -> "The-First-Chapter/Dr-Faciliers-Cards" */
function pfadAus(url) {
  const m = /\/Products\/Singles\/([A-Za-z0-9-]+)\/([A-Za-z0-9-]+)(?:\?|$)/.exec(String(url || ""));
  return m ? `${m[1]}/${m[2]}` : "";
}

const bildPfad = (url) => {
  const m = /^https:\/\/api\.lorcana\.ravensburger\.com\/images\/([\w./-]+)$/.exec(String(url || ""));
  return m ? m[1] : "";
};

function baueKatalog(en, de) {
  const deutsch = new Map((de?.cards || []).map((c) => [c.id, c.fullName]));
  const typen = new G.Tabelle();
  const gruppen = [];
  const gruppeVon = new Map();
  const jeSet = new Map();
  const doppelt = new Map();

  // Nach der festen ID: Der Zusatz ".2" bei doppelten Nummern darf nicht wandern
  for (const c of [...en.cards].sort((a, b) => a.id - b.id)) {
    const name = c.fullName;
    const { code, nr: roh } = kennungFuer(c);
    let bits = 0;
    if (c.allowedInFormats?.Core?.allowed) bits |= 1;
    if (c.allowedInFormats?.Infinity?.allowed) bits |= 2;
    if (!gruppeVon.has(name)) {
      const farben = (c.colors || String(c.color || "").split("-")).map((f) => FARBE[f] || "").join("");
      const d = deutsch.get(c.id);
      gruppeVon.set(name, gruppen.length);
      gruppen.push([name, d && d !== name ? d : 0, typen.nr(typVon(c)), farben, 0, c.cost || 0, bits, c.inkwell ? FLAG.tinte : 0, hoechstzahl(c)]);
    } else {
      gruppen[gruppeVon.get(name)][6] |= bits;
    }
    if (!jeSet.has(code)) {
      const s = en.sets[c.setCode];
      const eigen = code === `S${c.setCode}` || code === c.setCode;
      jeSet.set(code, { name: eigen ? s?.name || code : `Promos ${code}`, datum: s?.releaseDate || "", karten: [], groesse: 0 });
    }
    const s = jeSet.get(code);
    const k = leseKennung(c.fullIdentifier);
    if (k && /^\d+$/.test(k.von)) s.groesse = Number(k.von);

    // Gleiche Nummer zweimal (Promos verschiedener Jahrgaenge): die weiteren bekommen einen Zusatz
    const schon = doppelt.get(`${code}-${roh}`) || 0;
    doppelt.set(`${code}-${roh}`, schon + 1);
    const nr = schon ? `${roh}.${schon + 1}` : roh;

    const foil = (c.foilTypes || []).some((f) => f !== "None");
    const normal = !c.foilTypes?.length || c.foilTypes.includes("None");
    s.karten.push([
      nr,
      gruppeVon.get(name),
      c.rarity || "",
      bildPfad(c.images?.full),
      (normal ? 1 : 0) | (foil ? 2 : 0),
      c.externalLinks?.cardmarketId || 0,
      0,
      pfadAus(c.externalLinks?.cardmarketUrl),
      bildPfad(c.images?.thumbnail),
    ]);
  }

  const reihenfolge = [...jeSet].sort((a, b) => b[1].datum.localeCompare(a[1].datum) || a[0].localeCompare(b[0]));
  return {
    v: 1,
    spiel: "lor",
    bild: "https://api.lorcana.ravensburger.com/images/{x}",
    klein: "https://api.lorcana.ravensburger.com/images/{x}",
    sets: reihenfolge.map(([code, s]) => [code, s.name, s.datum, s.groesse]),
    typen: typen.liste,
    gruppen,
    karten: Object.fromEntries(reihenfolge.map(([code, s]) => [code, s.karten.sort((a, b) => G.nummernFolge(a[0], b[0]))])),
  };
}

const { preiseFuer } = require("./magic"); // dieselben Felder: normal und "-foil"

async function lade() {
  const [en, de] = await Promise.all([
    G.holeJson("https://lorcanajson.org/files/current/en/allCards.json"),
    G.holeJson("https://lorcanajson.org/files/current/de/allCards.json").catch((e) => {
      console.warn(`  Ohne deutsche Namen: ${e.message}`);
      return null;
    }),
  ]);
  return baueKatalog(en, de);
}

module.exports = { id: "lor", idCardmarket: 19, verlaufAbCent: 0, FORMATE, FLAG, leseKennung, kennungFuer, pfadAus, hoechstzahl, baueKatalog, preiseFuer, lade };
