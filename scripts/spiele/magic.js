// Magic: The Gathering - Katalog und Preise.
//
// Karten:  Scryfall, Massendatei "default_cards" (dafuer gedacht: scryfall.com/docs/api/bulk-data).
//          Jeder Druck nennt Cardmarkets Produktnummer - geraten werden muss hier nichts.
// Preise:  Cardmarkets eigene Tagesdatei, wie bei One Piece.
// Deutsche Namen und Groesse der Grundsets seit 2023: MTGJSON (MIT-Lizenz).

const zlib = require("zlib");
const readline = require("readline");
const { Readable } = require("stream");
const G = require("./gemeinsam");

/** Bit je Spielformat. Die App kennt dieselbe Reihenfolge (lib/spiel_magic.dart). */
const FORMATE = ["standard", "pioneer", "modern", "legacy", "vintage", "pauper", "commander", "premodern", "duel"];
const BESCHRAENKT = 1 << 9; // in Vintage nur einmal erlaubt

/** Eigenschaften einer Karte fuer den Deckbau. */
const FLAG = { kommandeur: 1, partner: 2, hintergrund: 4, gameChanger: 8, standardland: 16 };

const SELTENHEIT = { common: "C", uncommon: "U", rare: "R", mythic: "M", special: "S", bonus: "B" };

const KEINE_KARTEN = new Set([
  "token", "double_faced_token", "emblem", "art_series", "planar", "scheme", "vanguard", "front_card",
]);

/** Kategorie aus der Typzeile der Vorderseite - danach filtert und gruppiert die App. */
function kategorie(typzeile) {
  const vorn = String(typzeile || "").split(" // ")[0];
  for (const [wort, name] of [
    ["Creature", "CREATURE"], ["Planeswalker", "PLANESWALKER"], ["Battle", "BATTLE"], ["Land", "LAND"],
    ["Instant", "INSTANT"], ["Sorcery", "SORCERY"], ["Artifact", "ARTIFACT"], ["Enchantment", "ENCHANTMENT"],
  ]) {
    if (new RegExp(`\\b${wort}\\b`).test(vorn)) return name;
  }
  return "OTHER";
}

const regelText = (c) => c.oracle_text ?? (c.card_faces || []).map((f) => f.oracle_text || "").join("\n");

/** Wie oft eine Karte im Deck stehen darf: 0 = uebliche Grenze, 99 = beliebig. */
function hoechstzahl(c) {
  const t = regelText(c);
  if (/^Basic\b/.test(c.type_line || "") || /any number of cards named/i.test(t)) return 99;
  const m = /up to (\w+) cards named/i.exec(t);
  const zahl = m && { two: 2, three: 3, five: 5, six: 6, seven: 7, eight: 8, nine: 9, ten: 10 }[m[1].toLowerCase()];
  return zahl || 0;
}

/** Darf die Karte Kommandeur sein (allein oder zu zweit)? */
function eigenschaften(c) {
  const vorn = String(c.type_line || "").split(" // ")[0];
  const text = regelText(c);
  const worte = (c.keywords || []).map((k) => k.toLowerCase());
  let f = 0;
  const legendaer = /\bLegendary\b/.test(vorn);
  const kreatur = /\bCreature\b/.test(vorn);
  // Seit 2025 auch legendaere Fahrzeuge und Raumschiffe mit Staerke/Widerstandskraft
  const gefaehrt = /\b(Vehicle|Spacecraft)\b/.test(vorn) && (c.power ?? c.card_faces?.[0]?.power) !== undefined;
  if ((legendaer && (kreatur || gefaehrt)) || /can be your commander/i.test(text)) f |= FLAG.kommandeur;
  if (
    worte.some((k) => k === "partner" || k === "partner with" || k === "friends forever" || k === "doctor's companion") ||
    /choose a background/i.test(text) || (legendaer && /\bTime Lord Doctor\b/.test(vorn))
  ) f |= FLAG.partner;
  if (/\bBackground\b/.test(vorn)) f |= FLAG.hintergrund;
  if (c.game_changer) f |= FLAG.gameChanger;
  if (/^Basic\b/.test(vorn)) f |= FLAG.standardland;
  return f;
}

function formatBits(legalitaeten = {}) {
  let bits = 0;
  FORMATE.forEach((f, i) => {
    if (legalitaeten[f] === "legal" || legalitaeten[f] === "restricted") bits |= 1 << i;
  });
  if (legalitaeten.vintage === "restricted") bits |= BESCHRAENKT;
  return bits;
}

/** Gehoert dieser Scryfall-Eintrag in den Katalog? Keine digitalen Karten, Spielsteine, Uebergroessen. */
function istKarte(c) {
  return !c.digital && !c.oversized && !KEINE_KARTEN.has(c.layout) && (c.games || ["paper"]).includes("paper");
}

/** Umkehrbare Drucke heissen "Sol Ring // Sol Ring" - es ist trotzdem ein Sol Ring. */
function nameVon(c) {
  if (c.layout === "reversible_card") return c.card_faces?.[0]?.name || c.name.split(" // ")[0];
  return c.name;
}

/** Deutsche Namen: {englischer Name: deutscher Name}. */
function deutscheNamen(atomic) {
  const namen = new Map();
  for (const [name, seiten] of Object.entries(atomic)) {
    for (const s of seiten) {
      const de = (s.foreignData || []).find((f) => f.language === "German" && f.name);
      if (de && de.name !== name) {
        namen.set(name, de.name);
        break;
      }
    }
  }
  return namen;
}

/**
 * Baut den Katalog. [karten]: Scryfall-Eintraege, [deutsch]: Map Name -> deutscher Name,
 * [setGroessen]: Map Set-Kuerzel -> aufgedruckte Kartenzahl.
 */
function baueKatalog(karten, deutsch = new Map(), setGroessen = new Map()) {
  const typen = new G.Tabelle();
  const gruppen = [];
  const gruppeVon = new Map();
  const sets = new Map();

  for (const c of karten) {
    if (!istKarte(c)) continue;
    const name = nameVon(c);
    const typzeile = c.type_line || c.card_faces?.[0]?.type_line || "";
    const vorn = c.card_faces?.[0];
    if (!gruppeVon.has(name)) {
      const farben = (c.colors ?? vorn?.colors ?? []).join("");
      const identitaet = (c.color_identity || []).join("");
      gruppeVon.set(name, gruppen.length);
      gruppen.push([
        name,
        deutsch.get(name) || 0,
        typen.nr([typzeile, kategorie(typzeile)]),
        farben,
        identitaet === farben ? 0 : identitaet || "-",
        Math.round(c.cmc ?? vorn?.cmc ?? 0),
        formatBits(c.legalities),
        eigenschaften({ ...c, type_line: typzeile }),
        hoechstzahl({ ...c, type_line: typzeile }),
      ]);
    }
    const code = c.set.toUpperCase();
    if (!sets.has(code)) sets.set(code, { name: c.set_name, datum: c.released_at || "", karten: [] });
    const s = sets.get(code);
    if (c.released_at && c.released_at > s.datum) s.datum = c.released_at;
    const normal = (c.finishes || ["nonfoil"]).includes("nonfoil");
    const foil = (c.finishes || []).some((f) => f !== "nonfoil");
    s.karten.push([
      String(c.collector_number),
      gruppeVon.get(name),
      SELTENHEIT[c.rarity] || "C",
      c.id,
      (normal ? 1 : 0) | (foil ? 2 : 0),
      c.cardmarket_id || 0,
    ]);
  }

  const reihenfolge = [...sets].sort((a, b) => b[1].datum.localeCompare(a[1].datum) || a[0].localeCompare(b[0]));
  return {
    v: 1,
    spiel: "mtg",
    bild: "https://cards.scryfall.io/normal/front/{1}/{2}/{x}.jpg",
    klein: "https://cards.scryfall.io/small/front/{1}/{2}/{x}.jpg",
    sets: reihenfolge.map(([code, s]) => [code, s.name, s.datum, setGroessen.get(code) || 0]),
    typen: typen.liste,
    gruppen,
    karten: Object.fromEntries(reihenfolge.map(([code, s]) => [code, s.karten.sort((a, b) => G.nummernFolge(a[0], b[0]))])),
  };
}

/** Diese Sets steckten in Boostern. */
const BOOSTER = new Set(["expansion", "core", "masters", "draft_innovation"]);

/**
 * Taugt [groesse] als Grundset? Die Nummern bis dahin muessen (fast) lueckenlos da sein. Und dahinter
 * muessen Zweitmotive stehen - oder das Set steckte in Boostern und sein Grundset ist ein guter Teil
 * davon. Ohne das gaelten bei Commander-Decks 380 von 400 Karten als Sondermotive, bei Jumpstart und
 * vielen Promos fast alle.
 */
function istGrundset(karten, groesse, art) {
  if (!(groesse > 0) || groesse >= karten.length) return false;
  const vorn = karten.filter(([nr]) => /^\d+$/.test(nr) && Number(nr) <= groesse);
  if (vorn.length < groesse * 0.95) return false;
  const namen = new Set(vorn.map((k) => k[1]));
  const dahinter = karten.filter((k) => !vorn.includes(k));
  const zweitmotive = dahinter.filter((k) => namen.has(k[1])).length / dahinter.length;
  return zweitmotive >= 0.4 || (BOOSTER.has(art) && groesse >= karten.length / 4);
}

/**
 * Seit Fruehjahr 2023 steht auf Magic-Karten keine Gesamtzahl mehr, und bei einigen aelteren Sets
 * nennt Scryfall sie nicht. Ohne sie zaehlte jedes Schaukasten-Motiv zum normalen Set.
 * [setListe]: MTGJSONs SetList; faellt sie aus, gilt der Stand von [vorher].
 */
function ergaenzeGroessen(katalog, setListe, vorher) {
  const je = new Map((setListe || []).map((s) => [String(s.code).toUpperCase(), s]));
  const alt = new Map((vorher?.sets || []).map((s) => [s[0], s[3]]));
  for (const s of katalog.sets) {
    if (s[3]) continue;
    const m = je.get(s[0]);
    if (!setListe) s[3] = alt.get(s[0]) || 0;
    else if (m && istGrundset(katalog.karten[s[0]], m.baseSetSize, m.type)) s[3] = m.baseSetSize;
  }
  return katalog;
}

/**
 * Preis je Karten-ID. "-FOIL" ist die Foil-Fassung einer Karte, die es auch normal gibt; eine
 * Karte, die es nur als Foil gibt, traegt keinen Zusatz.
 */
function preiseFuer(katalog, cm, zusatz = "-foil") {
  const preise = {};
  for (const [code, karten] of Object.entries(katalog.karten)) {
    for (const [nr, , , , f, idProduct] of karten) {
      const eintrag = cm.preise.get(idProduct);
      if (!eintrag) continue;
      const id = `${code}-${nr}`;
      const normal = G.preisAus(eintrag);
      const foil = G.preisAus(eintrag, zusatz);
      if (f === 2) {
        if (foil ?? normal) preise[id] = foil ?? normal;
        continue;
      }
      if (normal) preise[id] = normal;
      if (f & 2 && foil) preise[`${id}-FOIL`] = foil;
    }
  }
  return preise;
}

/** Liest die gepackte Scryfall-Datei zeilenweise - ausgepackt waere sie ein halbes Gigabyte. */
async function* zeilen(gz) {
  const strom = Readable.from([gz]).pipe(zlib.createGunzip());
  for await (const zeile of readline.createInterface({ input: strom, crlfDelay: Infinity })) {
    const t = zeile.trim();
    if (t.startsWith("{")) yield JSON.parse(t.replace(/,$/, ""));
  }
}

async function lade(cm, vorher) {
  const uebersicht = await G.holeJson("https://api.scryfall.com/bulk-data", { headers: { Accept: "application/json" } });
  const datei = uebersicht.data.find((d) => d.type === "default_cards");
  const adresse = datei?.jsonl_download_uri;
  if (!adresse) throw new Error("Scryfall nennt keine Massendatei mehr");
  const mtgjson = (datei, was) =>
    G.hole(`https://mtgjson.com/api/v5/${datei}.json.gz`, { sekunden: 300 })
      .then((r) => JSON.parse(zlib.gunzipSync(r.daten).toString("utf8")).data)
      .catch((e) => {
        G.ausfall(`${was}: ${e.message}`);
        return null;
      });
  const [gz, atomic, setListe, sets] = await Promise.all([
    G.hole(adresse, { sekunden: 300 }),
    mtgjson("AtomicCards", "Deutsche Namen"),
    mtgjson("SetList", "Groesse der Grundsets"),
    G.holeJson("https://api.scryfall.com/sets", { headers: { Accept: "application/json" } }),
  ]);
  const deutsch = atomic ? deutscheNamen(atomic) : new Map();
  const groessen = new Map(sets.data.filter((s) => s.printed_size).map((s) => [s.code.toUpperCase(), s.printed_size]));
  const karten = [];
  for await (const c of zeilen(gz.daten)) if (istKarte(c)) karten.push(schlank(c));
  return ergaenzeGroessen(baueKatalog(karten, deutsch, groessen), setListe, vorher);
}

/** Nur, was der Katalog braucht - 105.000 volle Eintraege waeren ueber ein Gigabyte Speicher. */
function schlank(c) {
  const f = c.card_faces?.[0];
  return {
    id: c.id, name: c.name, layout: c.layout, set: c.set, set_name: c.set_name, released_at: c.released_at,
    collector_number: c.collector_number, rarity: c.rarity, finishes: c.finishes, cardmarket_id: c.cardmarket_id,
    type_line: c.type_line, colors: c.colors, color_identity: c.color_identity, cmc: c.cmc, legalities: c.legalities,
    oracle_text: regelText(c), keywords: c.keywords, power: c.power, game_changer: c.game_changer,
    card_faces: f && [{ name: f.name, type_line: f.type_line, colors: f.colors, cmc: f.cmc, power: f.power }],
  };
}

module.exports = {
  id: "mtg",
  idCardmarket: 1,
  verlaufAbCent: 50,
  FORMATE,
  BESCHRAENKT,
  FLAG,
  kategorie,
  hoechstzahl,
  eigenschaften,
  formatBits,
  istKarte,
  deutscheNamen,
  baueKatalog,
  istGrundset,
  ergaenzeGroessen,
  preiseFuer,
  lade,
};
