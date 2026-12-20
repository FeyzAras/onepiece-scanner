// Cardmarket-Adressen der Produktseiten: aus Produktname, Ausgabe und Cardmarkets V-Zaehlung.
// Reine Funktionen, dazu ein Pruefwerkzeug fuer die Kommandozeile (unten).
// Tests: cardmarket-adressen.test.js
//
// ── Wozu ─────────────────────────────────────────────────────────────────────
// Der Knopf "Angebote aus Deutschland" oeffnet Cardmarkets Produktseite einer Version:
//   https://www.cardmarket.com/de/OnePiece/Products/Singles/<Ausgabe>/<Produkt>?sellerCountry=7
//   etwa .../Singles/The-Dominance-of-God/Loki-OP17-119-V2
// Die Kurzadresse /Products?idProduct=<Nr> aus v0.16.0 fuehrte bei One Piece zur Anmeldung.
//
// ── Der Produktteil: feste Regel ─────────────────────────────────────────────
// "Monkey.D.Luffy (OP01-024)" -> "MonkeyDLuffy-OP01-024", "Bell-mère" -> "Bell-mere".
// Steht derselbe Name mehrfach in einer Ausgabe, haengt Cardmarket -V1, -V2 ... an - meist in
// der Folge der Produktnummern, aber nicht immer: Bei Kin´emon OP02-025 (Paramount War) legte
// Cardmarket die Alt-Art vor dem Erscheinen an und fuehrt trotzdem die Normalversion als V1.
// Alle Belege passen zu "Normaldruck zuerst, dann nach Nummer". Sicher ist die Nummer deshalb
// nur, wenn das aelteste Produkt klar das guenstigste ist - dann sagen beide Lesarten dasselbe.
// Sonst oeffnet die App die Versions-Uebersicht der Karte statt zu raten.
//
// ── Der Ausgabeteil: keine Regel ─────────────────────────────────────────────
// OP16 heisst "OP16", OP18 "The-Dominance-of-God", ST01 "STARTER-DECK-Straw-Hat-Crew", die
// japanische Romance Dawn "Romance-Dawn-Japanese". Das steht in keiner Export-Datei - deshalb
// die gepflegte Tabelle cardmarket-ausgaben.json, jede Zeile mit Beleg (echte Adresse).
// Belege und Herleitung: ENTWICKLUNG.md, "Angebote auf Cardmarket".

const fs = require("fs");
const path = require("path");

const TABELLE = path.join(__dirname, "cardmarket-ausgaben.json");

/// Was in einem Adressteil stehen darf. Alles andere wird nicht weitergegeben.
const ADRESSTEIL_RE = /^[A-Za-z0-9-]+$/;

/// Cardmarkets Schreibweise eines Namens in der Adresse: Akzente zum Grundbuchstaben, alles
/// ausser Buchstaben, Ziffern, Leerzeichen und Bindestrich faellt weg, Folgen aus Leerzeichen
/// und Bindestrichen werden ein "-". Jeder Fall ist an einer echten Adresse belegt.
function adressTeil(text) {
  return String(text || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^A-Za-z0-9\s-]/g, "")
    .trim()
    .replace(/[\s-]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

/// Ist die Folge der Produktnummern auch Cardmarkets V-Folge? [preise] in Nummernfolge.
/// Ja, wenn das aelteste Produkt hoechstens halb so viel kostet wie jedes andere: Dann ist es
/// der Normaldruck, und "nach Nummer" und "Normaldruck zuerst" ergeben dieselbe Zaehlung.
/// Fehlt ein Preis, laesst sich das nicht sagen.
function vNummerSicher(preise) {
  if (preise.length < 2) return true;
  if (!preise.every((x) => typeof x === "number" && x > 0)) return false;
  return preise[0] * 2 <= Math.min(...preise.slice(1));
}

/// Adressteile aller Produkte: Map idProduct -> { karte, v }.
///   karte  Kartenteil, etwa "Loki-OP17-119" - auch fuer die Versions-Uebersicht der Karte
///   v      fehlt: Name in der Ausgabe eindeutig, Adresse ohne Zusatz
///          n > 0: Zusatz "-Vn"
///          0:     Zusatz noetig, Nummer aber nicht sicher - nur die Versions-Uebersicht
/// [preisVon](idProduct) liefert einen Preis in Euro oder null.
///
/// Ergeben zwei verschiedene Namen einer Ausgabe denselben Kartenteil, ist unklar, wie
/// Cardmarket sie trennt: Diese Produkte bekommen gar keinen Eintrag ([kollisionen]).
function produktPfade(products, preisVon = () => null) {
  const gruppen = new Map();
  for (const p of products) {
    const schluessel = `${p.idExpansion}|${p.name}`;
    if (!gruppen.has(schluessel)) gruppen.set(schluessel, []);
    gruppen.get(schluessel).push(p);
  }

  // Kartenteil je Ausgabe -> verschiedene Namen, die ihn ergeben
  const namenJeTeil = new Map();
  for (const g of gruppen.values()) {
    const schluessel = `${g[0].idExpansion}|${adressTeil(g[0].name)}`;
    if (!namenJeTeil.has(schluessel)) namenJeTeil.set(schluessel, new Set());
    namenJeTeil.get(schluessel).add(g[0].name);
  }

  const pfade = new Map();
  const kollisionen = [];
  for (const g of gruppen.values()) {
    const karte = adressTeil(g[0].name);
    if (!karte) continue;
    if (namenJeTeil.get(`${g[0].idExpansion}|${karte}`).size > 1) {
      kollisionen.push(...g.map((p) => ({ idProduct: p.idProduct, idExpansion: p.idExpansion, name: p.name, karte })));
      continue;
    }
    if (g.length === 1) {
      pfade.set(g[0].idProduct, { karte });
      continue;
    }
    g.sort((a, b) => a.idProduct - b.idProduct);
    const sicher = vNummerSicher(g.map((p) => preisVon(p.idProduct)));
    g.forEach((p, i) => pfade.set(p.idProduct, { karte, v: sicher ? i + 1 : 0 }));
  }
  return { pfade, kollisionen };
}

/// Produktteil der Adresse ("Loki-OP17-119-V2"), oder null, wenn die V-Nummer unsicher ist.
function produktTeil(pfad) {
  if (!pfad) return null;
  if (pfad.v === undefined) return pfad.karte;
  return pfad.v > 0 ? `${pfad.karte}-V${pfad.v}` : null;
}

/// Die gepflegte Tabelle: { tabelle: Map idExpansion -> Eintrag, fehler: [...] }.
/// Eintrag: { pfad, belege, grund, titel, name }
///   pfad    Ausgabeteil der Adresse, etwa "The-Dominance-of-God"
///   belege  echte Cardmarket-Adressen (Archiv, Suchtreffer, Nutzer), mindestens eine mit diesem Pfad
///   grund   wie ordneAusgabeZu entschieden hat: A, E, N oder X
///   titel   Titel der Ausgabe-Seite aus einem Suchtreffer, wenn er zur Entscheidung gehoert
///   name    Anzeigename statt unseres erschlossenen (nur, wenn ein Treffertitel ihn zeigt)
/// Unbrauchbare Zeilen fallen weg und stehen in [fehler] - der taegliche Preislauf soll an
/// einem Tippfehler nicht scheitern. Der Test prueft die echte Datei auf leere [fehler].
function ladeAusgabenTabelle(datei = TABELLE) {
  const tabelle = new Map();
  const fehler = [];
  let roh;
  try {
    roh = JSON.parse(fs.readFileSync(datei, "utf8").replace(/^\uFEFF/, ""));
  } catch (e) {
    return { tabelle, fehler: [`${path.basename(datei)} nicht lesbar: ${e.message}`] };
  }
  const text = (x) => (typeof x === "string" && x.trim() ? x.trim() : null);
  const proPfad = new Map();
  for (const [schluessel, eintrag] of Object.entries(roh.ausgaben || {})) {
    const id = Number(schluessel);
    if (!Number.isInteger(id) || id <= 0) {
      fehler.push(`Ausgabe "${schluessel}": keine Ausgabe-Nummer`);
      continue;
    }
    if (!eintrag || typeof eintrag.pfad !== "string" || !ADRESSTEIL_RE.test(eintrag.pfad)) {
      fehler.push(`Ausgabe ${id}: Pfad fehlt oder enthaelt unerlaubte Zeichen`);
      continue;
    }
    const belege = Array.isArray(eintrag.belege) ? eintrag.belege.filter((b) => typeof b === "string" && /^https:\/\/www\.cardmarket\.com\//.test(b)) : [];
    if (!belege.length || belege.length !== eintrag.belege.length) {
      fehler.push(`Ausgabe ${id}: Belege fehlen oder sind keine Cardmarket-Adressen`);
      continue;
    }
    if (!belege.some((b) => zerlegeAdresse(b)?.ausgabe === eintrag.pfad)) {
      fehler.push(`Ausgabe ${id}: kein Beleg zeigt den Pfad ${eintrag.pfad}`);
      continue;
    }
    if (proPfad.has(eintrag.pfad)) {
      fehler.push(`Ausgaben ${proPfad.get(eintrag.pfad)} und ${id} haben denselben Pfad ${eintrag.pfad}`);
      continue;
    }
    proPfad.set(eintrag.pfad, id);
    tabelle.set(id, { pfad: eintrag.pfad, belege, grund: text(eintrag.grund), titel: text(eintrag.titel), name: text(eintrag.name) });
  }
  return { tabelle, fehler };
}

/// Prueft jede Zeile der Tabelle gegen den aktuellen Katalog: Ergeben ihre Belege mit
/// ordneAusgabeZu noch dieselbe Ausgabe? Liefert Warnungen (Text) - Produkte koennen umziehen,
/// der Pfad einer Ausgabe aendert sich dadurch nicht. Darum nur Warnung, kein Ausschluss.
function pruefeTabelle(tabelle, { gruppen, labels }) {
  const warnungen = [];
  for (const [id, eintrag] of tabelle) {
    if (!labels.has(id)) {
      warnungen.push(`Ausgabe ${id} (${eintrag.pfad}) gibt es im Katalog nicht mehr`);
      continue;
    }
    const vergeben = new Map([...tabelle].filter(([andere]) => andere !== id).map(([andere, e]) => [andere, e.pfad]));
    const adressen = eintrag.belege.filter((b) => zerlegeAdresse(b)?.ausgabe === eintrag.pfad);
    const titel = eintrag.titel ? [eintrag.titel] : [];
    const r = ordneAusgabeZu({ adressen, gruppen, labels, titel, vergeben });
    if (r.id !== id) warnungen.push(`Ausgabe ${id} (${eintrag.pfad}): Belege ergeben heute ${r.id ?? r.grund}`);
  }
  return warnungen;
}

/// Zerlegt eine Cardmarket-Adresse. null, wenn es keine One-Piece-Adresse ist.
///   .../Products/Singles/OP17/Shanks-OP17-022-V1 -> { ausgabe: "OP17", karte: "Shanks-OP17-022", v: 1 }
///   .../Products/Singles/OP17                    -> { ausgabe: "OP17" }
///   .../Expansions/OP17                          -> { ausgabe: "OP17" }
///   .../Cards/Nami-OP01-016/Versions             -> { karte: "Nami-OP01-016" }
/// Steht idExpansion=<Nr> in der Adresse, kommt sie als [idExpansion] mit.
function zerlegeAdresse(adresse) {
  let url;
  try {
    url = new URL(adresse);
  } catch {
    return null;
  }
  if (!/(^|\.)cardmarket\.com$/.test(url.hostname)) return null;
  let teile;
  try {
    teile = url.pathname.split("/").filter(Boolean).map(decodeURIComponent);
  } catch {
    return null;
  }
  const i = teile.indexOf("OnePiece");
  if (i < 0) return null;
  const [art, a, b, c] = teile.slice(i + 1);
  const idExpansion = Number(url.searchParams.get("idExpansion")) || null;

  const ergebnis = { ausgabe: null, karte: null, v: undefined, idExpansion };
  const produkt = (teil) => {
    const m = /^(.+)-V(\d+)$/.exec(teil);
    ergebnis.karte = m ? m[1] : teil;
    ergebnis.v = m ? Number(m[2]) : undefined;
  };
  if (art === "Products" && a === "Singles" && b) {
    ergebnis.ausgabe = b;
    if (c) produkt(c);
  } else if (art === "Expansions" && a) {
    ergebnis.ausgabe = a;
  } else if (art === "Cards" && a) {
    ergebnis.karte = a;
  } else {
    return null;
  }
  return ergebnis;
}

/// Passt eine Produkt-Adresse zu einer Ausgabe? Dort gibt es den Kartenteil - bei "-Vn"
/// mindestens n-mal. Ohne Zusatz genuegt ein Produkt: Suchmaschinen und Archiv kennen alte
/// Adressen aus der Zeit, bevor eine zweite Version dazukam (OP17/Charlotte-Katakuri-OP17-103
/// steht heute als V1/V2 in OP17 - "genau einmal" haette die Asia-Ausgabe getroffen).
/// [gruppen]: Map "idExpansion|karte" -> Anzahl (gruppenGroessen).
function produktPasstZurAusgabe(zerlegt, idExpansion, gruppen) {
  if (!zerlegt || !zerlegt.karte) return false;
  const anzahl = gruppen.get(`${idExpansion}|${zerlegt.karte}`) || 0;
  return zerlegt.v === undefined ? anzahl >= 1 : anzahl >= zerlegt.v;
}

/// Traegt unsere Ausgabe [label] den Namen aus dem Pfad oder aus dem Titel einer Ausgabe-Seite?
/// "Japanese" und "Non-English" gelten als gleich: Aeltere japanische Ausgaben hat Cardmarket
/// in "(Non-English)" umbenannt und die Adresse behalten - Romance-Dawn-Japanese ist
/// "Romance Dawn (Non-English)", Starter-Deck-3D2Y-Japanese hat den Seitentitel
/// "Starter Deck: 3D2Y (Japanese)". Mehrfach belegt, jeweils neben der direkt belegten
/// englischen Ausgabe (Romance Dawn, Paramount War, Anime 25th).
function nameTrifft(label, pfad, titel = []) {
  const gleich = (teil) => teil.replace(/-Japanese$/, "-Non-English");
  const teil = gleich(adressTeil(label));
  if (!teil) return false;
  if (teil === gleich(pfad)) return true;
  return titel.some((t) => gleich(adressTeil(String(t).replace(/\s+Singles$/, ""))) === teil);
}

/// Sprach- oder Regionszusatz einer Ausgabe: "asia", "fremd" (Non-English/Japanese) oder null.
function zusatzVonLabel(label) {
  if (/\(Asia Region Legal\)/i.test(label || "")) return "asia";
  if (/\((Non-English|Japanese)\)/i.test(label || "")) return "fremd";
  return null;
}
function zusatzVonPfad(pfad) {
  if (/-Asia-Region-Legal$/.test(pfad)) return "asia";
  if (/-(Non-English|Japanese)$/.test(pfad)) return "fremd";
  return null;
}

/// Passt der Zusatz? Jede belegte Asia-Ausgabe endet im Pfad auf -Asia-Region-Legal, jede
/// Non-English-Ausgabe auf -Non-English oder -Japanese, englische haben keinen Zusatz. Die Regel
/// gilt nur in eine Richtung: Traegt unser Name einen Zusatz, muss der Pfad ihn haben. Namen
/// ohne Zusatz schliesst sie nicht aus - Promo-Sammlungen haben bei uns nur Behelfsnamen
/// (5510 "Promo-Sammlung" ist Unnumbered-Promos-Japanese).
function zusatzPasst(label, pfad) {
  const z = zusatzVonLabel(label);
  return z === null || z === zusatzVonPfad(pfad);
}

/// Welche Ausgabe meinen echte Adressen mit demselben Ausgabe-Pfad? Werkzeug zur Pflege der
/// Tabelle. Belegt ist eine Ausgabe nur, wenn die Adressen genau eine treffen:
///   A  idExpansion=<Nr> steht in einer Adresse (Cardmarkets Filterformular schreibt beides)
///   E  die Produkt-Adressen passen zusammen nur zu einer Ausgabe
///   Z  von den passenden hat genau eine den Sprachzusatz des Pfads (zusatzPasst)
///   N  unter den passenden traegt genau eine den Namen (nameTrifft)
///   X  nach Abzug der anderweitig belegten Ausgaben [vergeben] bleibt genau eine - nur bei
///      mindestens zwei Produkt-Adressen, damit keine Kette aus Einzelfunden entsteht
/// Passen nicht alle Produkt-Adressen zur selben Ausgabe, zaehlt die Mehrheit, solange
/// hoechstens jede zehnte abweicht (alte Adressen, etwa DON-Karten vor ihrem Umzug).
/// [labels]: Map idExpansion -> unser Name. [titel]: Titel von Ausgabe-Seiten aus Suchtreffern.
/// Ergebnis: { id, grund, kandidaten, abweichend } - id ist null, wenn nichts eindeutig ist.
function ordneAusgabeZu({ adressen, gruppen, labels, titel = [], vergeben = new Map() }) {
  const ausgaben = [...labels.keys()].sort((a, b) => a - b);
  const zerlegt = adressen.map(zerlegeAdresse).filter((z) => z && z.ausgabe);
  const pfade = [...new Set(zerlegt.map((z) => z.ausgabe))];
  if (pfade.length !== 1) return { id: null, grund: pfade.length ? "verschiedene Pfade" : "keine Adresse", kandidaten: [], abweichend: [] };
  const pfad = pfade[0];

  const produkte = zerlegt.filter((z) => z.karte);
  const zaehler = new Map();
  const passend = produkte.map((z) => ausgaben.filter((id) => produktPasstZurAusgabe(z, id, gruppen)));
  for (const fit of passend) for (const id of fit) zaehler.set(id, (zaehler.get(id) || 0) + 1);
  const meist = Math.max(0, ...zaehler.values());
  let kandidaten = meist ? ausgaben.filter((id) => zaehler.get(id) === meist) : produkte.length ? [] : ausgaben;
  const abweichend = produkte.filter((z, i) => !kandidaten.every((id) => passend[i].includes(id)));
  if (abweichend.length * 10 > produkte.length) kandidaten = [];
  const ergebnis = (id, grund) => ({ id, grund, kandidaten, abweichend, pfad });

  const direkt = [...new Set(zerlegt.map((z) => z.idExpansion).filter(Boolean))];
  if (direkt.length === 1) return ergebnis(direkt[0], "A");
  if (direkt.length > 1) return ergebnis(null, "widerspruechliche idExpansion");
  if (produkte.length && kandidaten.length === 1) return ergebnis(kandidaten[0], "E");
  const mitZusatz = kandidaten.filter((id) => zusatzPasst(labels.get(id), pfad));
  if (produkte.length && mitZusatz.length === 1) return ergebnis(mitZusatz[0], "Z");
  const mitName = mitZusatz.filter((id) => nameTrifft(labels.get(id), pfad, titel));
  if (mitName.length === 1) return ergebnis(mitName[0], "N");
  if (produkte.length >= 2) {
    const frei = mitZusatz.filter((id) => !vergeben.has(id) || vergeben.get(id) === pfad);
    if (frei.length === 1) return ergebnis(frei[0], "X");
  }
  return ergebnis(null, kandidaten.length ? "mehrdeutig" : "keine passende Ausgabe");
}

/// Gruppengroessen je Ausgabe und Kartenteil, fuer [produktPasstZurAusgabe].
function gruppenGroessen(products) {
  const gruppen = new Map();
  for (const p of products) {
    const k = `${p.idExpansion}|${adressTeil(p.name)}`;
    gruppen.set(k, (gruppen.get(k) || 0) + 1);
  }
  return gruppen;
}

module.exports = {
  ADRESSTEIL_RE,
  TABELLE,
  adressTeil,
  vNummerSicher,
  produktPfade,
  produktTeil,
  ladeAusgabenTabelle,
  pruefeTabelle,
  zerlegeAdresse,
  produktPasstZurAusgabe,
  nameTrifft,
  zusatzPasst,
  ordneAusgabeZu,
  gruppenGroessen,
};

// ── Pruefwerkzeug ────────────────────────────────────────────────────────────
// node scripts/cardmarket-adressen.js [--titel "Titel der Ausgabe-Seite"] <Adresse> [...]
// node scripts/cardmarket-adressen.js --pruefe
// Ordnet echte Adressen (Suchtreffer, Archiv, vom Nutzer) einer unserer Ausgaben zu und
// schlaegt die Zeile fuer cardmarket-ausgaben.json vor. --pruefe prueft alle Zeilen der Tabelle.
// Braucht die Export-Dateien in data/ (node scripts/fetch-cardmarket.js).
function werkzeug(argumente) {
  const Z = require("./cardmarket-zuordnung");
  const DATA = path.join(__dirname, "..", "data");
  const lies = (f) => JSON.parse(fs.readFileSync(path.join(DATA, f), "utf8").replace(/^\uFEFF/, ""));
  const products = lies("cm_products_18.json").products;
  const nonsingles = fs.existsSync(path.join(DATA, "cm_nonsingles_18.json")) ? lies("cm_nonsingles_18.json").products : [];
  const namen = Z.ausgabenBenennen(products, nonsingles);
  const labels = new Map([...namen].map(([id, n]) => [id, n.label]));
  const gruppen = gruppenGroessen(products);
  const { tabelle, fehler } = ladeAusgabenTabelle();
  for (const f of fehler) console.log(`Tabelle: ${f}`);
  const anzahl = new Map();
  for (const p of products) anzahl.set(p.idExpansion, (anzahl.get(p.idExpansion) || 0) + 1);
  const beschreibe = (id) => `${id} "${labels.get(id) || "?"}" (${anzahl.get(id) || 0} Produkte)`;

  if (argumente[0] === "--pruefe") {
    const warnungen = pruefeTabelle(tabelle, { gruppen, labels });
    for (const w of warnungen) console.log(w);
    console.log(`${tabelle.size} Zeilen geprueft, ${warnungen.length} Warnungen, ${fehler.length} Fehler`);
    process.exitCode = warnungen.length || fehler.length ? 1 : 0;
    return;
  }

  const titel = [];
  const adressen = [];
  for (let i = 0; i < argumente.length; i++) {
    if (argumente[i] === "--titel") titel.push(argumente[++i] || "");
    else adressen.push(argumente[i]);
  }
  const jePfad = new Map();
  for (const a of adressen) {
    const z = zerlegeAdresse(a);
    if (!z || !z.ausgabe) {
      console.log(`${a}\n  keine Adresse mit Ausgabeteil (.../Products/Singles/<Ausgabe>/... oder .../Expansions/<Ausgabe>)`);
      continue;
    }
    if (!jePfad.has(z.ausgabe)) jePfad.set(z.ausgabe, []);
    jePfad.get(z.ausgabe).push(a);
  }
  for (const [pfad, liste] of jePfad) {
    const vergeben = new Map([...tabelle].filter(([, e]) => e.pfad !== pfad).map(([id, e]) => [id, e.pfad]));
    const r = ordneAusgabeZu({ adressen: liste, gruppen, labels, titel, vergeben });
    console.log(`\n${pfad} (${liste.length} Adresse${liste.length === 1 ? "" : "n"})`);
    if (r.kandidaten.length && r.kandidaten.length <= 12) {
      for (const id of r.kandidaten) {
        const e = tabelle.get(id);
        console.log(`  passt: ${beschreibe(id)}${e ? ` - in der Tabelle als ${e.pfad}` : ""}`);
      }
    } else if (r.kandidaten.length) {
      console.log(`  passt zu ${r.kandidaten.length} Ausgaben`);
    }
    for (const z of r.abweichend) console.log(`  weicht ab (alt?): ${z.karte}${z.v ? `-V${z.v}` : ""}`);
    if (r.id == null) {
      console.log(`  nicht eindeutig: ${r.grund}`);
      continue;
    }
    const bisher = tabelle.get(r.id);
    console.log(`  => ${beschreibe(r.id)}, Grund ${r.grund}`);
    if (bisher && bisher.pfad !== pfad) console.log(`  WIDERSPRUCH: Tabelle sagt ${bisher.pfad}`);
    else if (bisher) console.log("  Tabelle stimmt");
    else {
      const zeile = { pfad, grund: r.grund, ...(titel.length ? { titel: titel[0] } : {}), belege: liste };
      console.log(`  Vorschlag fuer cardmarket-ausgaben.json:\n  "${r.id}": ${JSON.stringify(zeile)}`);
    }
  }
}

if (require.main === module) {
  const argumente = process.argv.slice(2);
  if (!argumente.length) {
    console.log('Aufruf: node scripts/cardmarket-adressen.js [--titel "Titel"] <Cardmarket-Adresse> [...]');
    console.log("        node scripts/cardmarket-adressen.js --pruefe");
    process.exit(1);
  }
  werkzeug(argumente);
}
