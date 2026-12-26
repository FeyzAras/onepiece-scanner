// Bausteine fuer die Datenlaeufe der weiteren Kartenspiele (Magic, Pokemon, Lorcana,
// Dragon Ball Fusion World, Final Fantasy). One Piece hat seine eigene, aeltere Kette in scripts/.
//
// Ausgabe je Spiel in <ziel>/<spiel>/ (Format: ENTWICKLUNG.md, "Mehrere Kartenspiele"):
//   katalog.json.gz    Karten und Sets, aendert sich selten
//   preise.json.gz     Preis je Karten-ID, taeglich
//   versionen.json.gz  nur Fusion World: alle Cardmarket-Versionen je Nummer
//   meta.json.gz       Ranglisten und Decklisten
//   precons.json.gz    nur Magic
//   verlauf/set-<SET>.json  Preisverlauf je Set

const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

/** Bewusst allgemein gehalten: kein Projektname, keine Kontaktadresse. */
const KENNUNG = "card-catalog-tool/1.0";

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Was in diesem Lauf nicht zu holen war. Der Lauf endet damit rot (lauf.js), statt still. */
const ausfaelle = [];
function ausfall(text) {
  ausfaelle.push(text);
  console.log(`  AUSFALL ${text}`);
}

/**
 * Holt eine Adresse als Buffer. Bei 429 und 5xx bis zu zwei weitere Versuche mit Pause -
 * sagt der Server mit Retry-After, wie lange, gilt das.
 */
async function hole(url, { headers = {}, methode = "GET", body, sekunden = 120, versuche = 3 } = {}) {
  let fehler;
  for (let v = 0; v < versuche; v++) {
    if (v > 0) await sleep(fehler?.warten ?? 2000 * v);
    try {
      const res = await fetch(url, {
        method: methode,
        body,
        headers: { "User-Agent": KENNUNG, Accept: "*/*", ...headers },
        signal: AbortSignal.timeout(sekunden * 1000),
      });
      if (res.ok) return { daten: Buffer.from(await res.arrayBuffer()), kopf: res.headers };
      fehler = new Error(`HTTP ${res.status} bei ${url}`);
      fehler.status = res.status;
      if (res.status !== 429 && res.status < 500) throw fehler;
      const wartezeit = Number(res.headers.get("retry-after"));
      if (wartezeit > 0) fehler.warten = Math.min(wartezeit, 600) * 1000;
    } catch (e) {
      if (e.status && e.status !== 429 && e.status < 500) throw e;
      // "fetch failed" allein sagt nichts - der Grund steckt eine Ebene tiefer
      const grund = e.cause?.code || e.cause?.errors?.[0]?.code || e.cause?.message;
      fehler = grund ? new Error(`${e.message} (${grund}) bei ${new URL(url).host}`) : e;
    }
  }
  throw fehler;
}

const holeText = async (url, o) => (await hole(url, o)).daten.toString("utf8");
const holeJson = async (url, o) => JSON.parse(await holeText(url, o));

// ------------------------------------------------------------------------------ Cardmarket

const CM = "https://downloads.s3.cardmarket.com/productCatalog";

/** Cardmarkets taegliche Export-Dateien eines Spiels (zur freien Nutzung veroeffentlicht). */
async function ladeCardmarket(idSpiel) {
  const [produkte, preise] = await Promise.all([
    holeJson(`${CM}/productList/products_singles_${idSpiel}.json`),
    holeJson(`${CM}/priceGuide/price_guide_${idSpiel}.json`),
  ]);
  return {
    produkte: produkte.products,
    preise: new Map(preise.priceGuides.map((p) => [p.idProduct, p])),
    asOf: String(preise.createdAt || "").slice(0, 10),
  };
}

const PREISFELDER = ["trend", "avg", "avg7", "avg30", "low"];

/** Bester Preis eines Produkts in Euro, oder null. [zusatz]: "" normal, "-foil", "-holo". */
function preisAus(eintrag, zusatz = "") {
  if (!eintrag) return null;
  for (const feld of PREISFELDER) {
    const wert = eintrag[feld + zusatz];
    if (typeof wert === "number" && wert > 0) return Math.round(wert * 100) / 100;
  }
  return null;
}

// ------------------------------------------------------------------------------ TCGplayer

/**
 * Alle Gruppen eines Spiels mit Produkten und Preisen aus TCGCSV, dem taeglichen, frei
 * angebotenen Abzug des TCGplayer-Katalogs. [basis]: "https://tcgcsv.com/tcgplayer/<Spiel>".
 */
async function ladeTcgcsv(basis) {
  const gruppen = [];
  // Nacheinander mit kurzer Pause: Der Dienst ist kostenlos und bittet um Zurueckhaltung
  for (const gruppe of (await holeJson(`${basis}/groups`)).results) {
    const produkte = (await holeJson(`${basis}/${gruppe.groupId}/products`)).results;
    await sleep(100);
    const preise = (await holeJson(`${basis}/${gruppe.groupId}/prices`)).results;
    await sleep(100);
    gruppen.push({ gruppe, produkte, preise });
  }
  return gruppen;
}

// ------------------------------------------------------------------------------ Motive

/** Platz eines Motivs: "001" -> 0, "001-ALT" -> 1, "001-ALT4" -> 4 */
function altNr(nr) {
  const m = /-ALT(\d*)$/.exec(nr);
  return m ? Number(m[1] || 1) : 0;
}

/** Umkehrung von [altNr]: 0 -> "", 1 -> "-ALT", 4 -> "-ALT4" */
const altEndung = (platz) => (platz === 0 ? "" : platz === 1 ? "-ALT" : `-ALT${platz}`);

/** Karten eines Sets in Album-Folge: Nummer, darin die Motive. */
const motivFolge = (a, b) => nummernFolge(a[0].split("-")[0], b[0].split("-")[0]) || altNr(a[0]) - altNr(b[0]);

/** Plaetze aus dem letzten Katalog: "Nummer|Produkt" -> Platz, fuer [aufPlaetze]. */
function festePlaetze(katalog) {
  const fest = new Map();
  for (const [set, karten] of Object.entries(katalog?.karten || {})) {
    for (const [nr, , , produkt] of karten) fest.set(`${set}-${nr.split("-")[0]}|${produkt}`, altNr(nr));
  }
  return fest;
}

/**
 * Ordnet die Fassungen einer Nummer auf ihre festen Plaetze.
 *
 * Der Platz ist Teil der Karten-ID ("-ALT2") und steht so in den Sammlungen - einmal vergeben,
 * bleibt er. Neue Fassungen kommen hinten dazu, verschwundene hinterlassen eine Luecke.
 */
function aufPlaetze(liste, platz) {
  const bekannte = liste.filter((f) => platz(f) !== undefined);
  if (!bekannte.length) return liste;
  const folge = [];
  for (const f of bekannte) folge[platz(f)] = f;
  for (const f of liste) if (platz(f) === undefined) folge.push(f);
  return folge;
}

// ------------------------------------------------------------------------------ Dateien

function schreibeGz(datei, inhalt) {
  fs.mkdirSync(path.dirname(datei), { recursive: true });
  // Ohne Zeitstempel im Kopf: gleicher Inhalt ergibt dieselbe Datei
  const gz = zlib.gzipSync(Buffer.from(JSON.stringify(inhalt), "utf8"), { level: 9 });
  fs.writeFileSync(datei, gz);
  return gz.length;
}

function leseGz(datei, sonst = null) {
  try {
    return JSON.parse(zlib.gunzipSync(fs.readFileSync(datei)).toString("utf8"));
  } catch {
    return sonst;
  }
}

function leseJson(datei, sonst = null) {
  try {
    return JSON.parse(fs.readFileSync(datei, "utf8"));
  } catch {
    return sonst;
  }
}

// ------------------------------------------------------------------------------ Preisverlauf

/** "NEO-172-FOIL" -> "NEO" */
const setVon = (kartenId) => String(kartenId).split("-")[0];

/** So viele Tage bleiben taeglich stehen, davor je Woche ein Stand. */
const TAGE_TAEGLICH = 21;
const TAGE_GESAMT = 400;

/**
 * Welche Tage im Verlauf bleiben: die letzten drei Wochen vollstaendig, davor der jeweils
 * erste Stand einer Woche, hoechstens gut ein Jahr. Sonst wuechse der Verlauf der 160.000
 * Magic-Preise ohne Grenze.
 */
function tageAusduennen(tage, heute) {
  const alter = (t) => Math.round((Date.parse(heute) - Date.parse(t)) / 86400_000);
  const wochen = new Set();
  return [...new Set(tage)].sort().filter((t) => {
    const a = alter(t);
    if (a <= TAGE_TAEGLICH) return true;
    if (a > TAGE_GESAMT) return false;
    const woche = Math.floor(Date.parse(t) / (7 * 86400_000));
    if (wochen.has(woche)) return false;
    wochen.add(woche);
    return true;
  });
}

/**
 * Haengt den heutigen Stand an den Verlauf eines Sets.
 *
 * [alt]: {dates, prices} oder null, [heute]: {id: Euro}. Reihen, die nie [abCent] erreichen,
 * fallen weg - eine Karte, die immer 3 Cent kostet, braucht keine Kurve.
 */
function verlaufFortschreiben(alt, tag, heute, abCent = 0) {
  const gueltig = alt && Array.isArray(alt.dates) && alt.prices ? alt : { dates: [], prices: {} };
  const dates = tageAusduennen([...gueltig.dates, tag], tag);
  const platz = new Map(gueltig.dates.map((d, i) => [d, i]));
  const prices = {};
  for (const id of new Set([...Object.keys(gueltig.prices), ...Object.keys(heute)])) {
    const reihe = gueltig.prices[id] || [];
    const neu = dates.map((d) => {
      if (d === tag) return heute[id] > 0 ? Math.round(heute[id] * 100) : null;
      return reihe[platz.get(d)] ?? null;
    });
    const hoch = Math.max(0, ...neu.map((x) => x ?? 0));
    if (hoch > 0 && hoch >= abCent) prices[id] = neu;
  }
  return { dates, prices };
}

/**
 * Dateiname eines Verlaufs. Die Vorsilbe muss sein: Das Magic-Set Conflux heisst CON, und
 * "CON.json" ist unter Windows ein Geraetename - Git kann den Branch dort sonst nicht auschecken.
 */
const verlaufDatei = (set) => `set-${set}.json`;
const setDerDatei = (name) => /^set-([A-Za-z0-9._]+)\.json$/.exec(name)?.[1] ?? null;

/** Schreibt den Verlauf aller Sets. [vorher]: Ordner mit dem veroeffentlichten Stand. */
function schreibeVerlauf(ordner, vorher, tag, preise, abCent) {
  const jeSet = new Map();
  for (const [id, euro] of Object.entries(preise)) {
    const s = setVon(id);
    if (!jeSet.has(s)) jeSet.set(s, {});
    jeSet.get(s)[id] = euro;
  }
  // Sets, die heute keinen Preis haben, behalten ihren bisherigen Verlauf
  if (fs.existsSync(vorher)) {
    for (const s of fs.readdirSync(vorher).map(setDerDatei)) if (s && !jeSet.has(s)) jeSet.set(s, {});
  }
  fs.mkdirSync(ordner, { recursive: true });
  let bytes = 0;
  let reihen = 0;
  for (const [s, heute] of jeSet) {
    if (!/^[A-Za-z0-9._]+$/.test(s)) continue; // Set-Kuerzel sind Dateinamen
    const neu = verlaufFortschreiben(leseJson(path.join(vorher, verlaufDatei(s))), tag, heute, abCent);
    const anzahl = Object.keys(neu.prices).length;
    if (!anzahl) continue;
    const text = JSON.stringify(neu);
    fs.writeFileSync(path.join(ordner, verlaufDatei(s)), text, "utf8");
    bytes += text.length;
    reihen += anzahl;
  }
  return { sets: jeSet.size, reihen, bytes };
}

// ------------------------------------------------------------------------------ Namen

/** Wie die App Namen vergleicht: klein, ohne Akzente und Satzzeichen. */
function norm(text) {
  return String(text || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/ß/g, "ss")
    .replace(/æ/g, "ae")
    .replace(/œ/g, "oe")
    .replace(/[’'`´]/g, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
}

/** Nummern wie im Album: 2 vor 10, 10 vor 10a, Zahlen vor Kuerzeln wie TG01. */
function nummernFolge(a, b) {
  const za = /^\d+/.exec(a), zb = /^\d+/.exec(b);
  if (!za !== !zb) return za ? -1 : 1;
  if (za && Number(za[0]) !== Number(zb[0])) return Number(za[0]) - Number(zb[0]);
  return a.localeCompare(b, "en", { numeric: true });
}

/** Sammelt Texte und gibt ihnen Nummern - spart im Katalog die Wiederholungen. */
class Tabelle {
  constructor() {
    this.liste = [];
    this.platz = new Map();
  }
  nr(wert) {
    const k = typeof wert === "string" ? wert : JSON.stringify(wert);
    if (!this.platz.has(k)) {
      this.platz.set(k, this.liste.length);
      this.liste.push(wert);
    }
    return this.platz.get(k);
  }
}

module.exports = {
  KENNUNG,
  sleep,
  ausfaelle,
  ausfall,
  hole,
  holeText,
  holeJson,
  ladeCardmarket,
  preisAus,
  ladeTcgcsv,
  altNr,
  altEndung,
  motivFolge,
  festePlaetze,
  aufPlaetze,
  schreibeGz,
  leseGz,
  leseJson,
  setVon,
  tageAusduennen,
  verlaufFortschreiben,
  schreibeVerlauf,
  verlaufDatei,
  setDerDatei,
  norm,
  nummernFolge,
  Tabelle,
};
