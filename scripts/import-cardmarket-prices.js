// Spielt echte Cardmarket-Preise in data/cards.normalized.json ein und schreibt
// data/versions.json - alle Cardmarket-Versionen je Kartennummer, mit Ausgabe.
//
// Quelle: die von Cardmarket selbst taeglich veroeffentlichten Export-Dateien
// (angekuendigt 07/2025, ausdruecklich zur freien Nutzung in eigenen Anwendungen).
// Laden mit: node scripts/fetch-cardmarket.js
//
// ── Das Zuordnungsproblem ────────────────────────────────────────────────────
// Cardmarket fuehrt pro Kartennummer im Schnitt 4,2 Produkte, teils ueber 20:
// Originaldruck, Alt-Art, Nachdrucke in spaeteren Sets, Promos, Turnierpreise, dazu
// asiatische und nicht-englische Auflagen. Bei rund 80 % der Nummern liegt zwischen
// guenstigster und teuerster Version mindestens Faktor 5 - bei OP01-001 zwischen
// 1,96 EUR und 620 EUR. Einfach "irgendeinen" Preis zu nehmen waere grob irrefuehrend.
//
// Wie zugeordnet wird, steht in cardmarket-zuordnung.js. Kurz: Jedes Bandai-Motiv
// nennt sein Produkt; darueber wird die Cardmarket-Ausgabe gesucht, und innerhalb der
// Ausgabe nach Preis verteilt. Jede Karte bekommt
//   price         - die automatisch zugeordnete Version, mit "confidence"
//   priceOptions  - alle Preise dieser Nummer aufsteigend (nur noch fuer App-Versionen
//                   bis 0.12, die die Wahl als Listenplatz speichern)
// und data/versions.json die vollstaendige Liste zum Auswaehlen in der App.
//
// ── Adressen der Produktseiten (seit v0.16.1) ────────────────────────────────
// Jede Version traegt ihren Kartenteil und Cardmarkets V-Nummer, die Datei dazu den
// Ausgabeteil je Ausgabe (ausgabePfade). Daraus baut die App die Adresse der Produktseite:
//   .../de/OnePiece/Products/Singles/<Ausgabeteil>/<Kartenteil>[-V<n>]?sellerCountry=7
// Regel, V-Zaehlung und die gepflegte Tabelle der Ausgabeteile: cardmarket-adressen.js.

const fs = require("fs");
const path = require("path");
const Z = require("./cardmarket-zuordnung");
const A = require("./cardmarket-adressen");

const DATA = path.join(__dirname, "..", "data");

function readJson(file) {
  return JSON.parse(fs.readFileSync(path.join(DATA, file), "utf8").replace(/^﻿/, ""));
}

/** Bester verfuegbarer Preiswert eines Produkts, mit Angabe worauf er beruht. */
function pickPrice(entry) {
  if (!entry) return null;
  for (const basis of ["trend", "avg", "avg7", "avg30", "low"]) {
    const value = entry[basis];
    if (typeof value === "number" && value > 0) {
      return { amount: Math.round(value * 100) / 100, basis };
    }
  }
  return null;
}

/// Eine Version fuer die App, so knapp wie moeglich - die Datei wird taeglich geladen:
/// [idProduct, idExpansion, Preis in Cent, [Motive]?, "Kartenteil"?, V?]
/// Motive = Plaetze der Motive, deren automatische Version das ist (0 Normal, 1 -ALT,
/// k -ALTk). Meist eins, bei einem Nachdruck auch zwei. Leer oder fehlend, wenn die Version
/// keinem Motiv zugeordnet ist - die gibt es nur zum Auswaehlen.
/// Kartenteil und V aus cardmarket-adressen.js (produktPfade): V fehlt, wenn der Name in der
/// Ausgabe eindeutig ist, n heisst "-Vn", 0 heisst "Nummer unsicher". Steht ein Kartenteil
/// dabei, steht davor immer die Motivliste, notfalls leer - so bleibt jede Stelle eindeutig.
/// App-Versionen bis 0.16.0 lesen nur die ersten drei Stellen und eine Motivliste.
function versionsEintrag(p, motiveJeProdukt, pfade = new Map()) {
  const e = [p.idProduct, p.idExpansion, Math.round(p.amount * 100)];
  const motive = motiveJeProdukt.get(p.idProduct);
  const liste = motive && motive.length ? [...motive].sort((a, b) => a - b) : null;
  const pfad = pfade.get(p.idProduct);
  if (pfad) {
    e.push(liste || [], pfad.karte);
    if (pfad.v !== undefined) e.push(pfad.v);
  } else if (liste) {
    e.push(liste);
  }
  return e;
}

function main() {
  const productFile = readJson("cm_products_18.json");
  const priceFile = readJson("cm_prices_18.json");
  const nonsinglesDatei = path.join(DATA, "cm_nonsingles_18.json");
  const nonsingles = fs.existsSync(nonsinglesDatei) ? readJson("cm_nonsingles_18.json").products : [];
  if (!nonsingles.length) console.warn("Hinweis: cm_nonsingles_18.json fehlt - Ausgaben bleiben ohne Namen.");
  const cards = readJson("cards.normalized.json");

  const priceByProduct = new Map(priceFile.priceGuides.map((p) => [p.idProduct, p]));
  const ausgaben = Z.ausgabenBenennen(productFile.products, nonsingles);
  const ctx = { ausgaben, haupt: Z.hauptAusgaben(productFile.products, ausgaben) };

  // Adressteile aller Produkte und die gepflegte Tabelle der Ausgabeteile
  const { pfade, kollisionen } = A.produktPfade(productFile.products, (id) => pickPrice(priceByProduct.get(id))?.amount ?? null);
  const { tabelle, fehler: tabellenFehler } = A.ladeAusgabenTabelle();
  const labels = new Map([...ausgaben].map(([id, a]) => [id, a.label]));
  const tabellenWarnungen = A.pruefeTabelle(tabelle, { gruppen: A.gruppenGroessen(productFile.products), labels });

  // Alle Produkte je Kartennummer, mit Preis und Ausgabe
  const byNumber = new Map();
  let withoutNumber = 0;
  for (const p of productFile.products) {
    const m = Z.NUMMER_RE.exec(p.name);
    if (!m) { withoutNumber++; continue; }
    const price = pickPrice(priceByProduct.get(p.idProduct));
    if (!price) continue;
    const nummer = `${m[1]}-${m[2]}`;
    if (!byNumber.has(nummer)) byNumber.set(nummer, []);
    byNumber.get(nummer).push({ idProduct: p.idProduct, idExpansion: p.idExpansion, ...price });
  }

  const motiveJeNummer = new Map();
  for (const card of cards) {
    if (!motiveJeNummer.has(card.baseId)) motiveJeNummer.set(card.baseId, []);
    motiveJeNummer.get(card.baseId).push(card);
  }

  const asOf = (priceFile.createdAt || "").slice(0, 10);
  const stats = { eindeutig: 0, paar: 0, unsicher: 0, ohnePreis: 0 };
  const versionen = {};
  const benutzt = new Set();

  for (const [nummer, motive] of motiveJeNummer) {
    const produkte = byNumber.get(nummer) || [];
    const { standard } = produkte.length ? Z.ordneZu(nummer, motive, produkte, ctx) : { standard: new Map() };
    const optionen = [...produkte].sort((a, b) => a.amount - b.amount).map((p) => p.amount);

    for (const card of motive) {
      const s = standard.get(card.id);
      if (!s) {
        delete card.price;
        stats.ohnePreis++;
      } else {
        card.price = {
          amount: s.produkt.amount,
          currency: "EUR",
          basis: s.produkt.basis,
          source: "cardmarket",
          asOf,
          idProduct: s.produkt.idProduct,
          // eindeutig | paar | unsicher - wie sicher die Zuordnung zur Druckvariante ist
          confidence: s.sicherheit,
        };
        stats[s.sicherheit]++;
      }
      if (optionen.length > 1) card.priceOptions = optionen;
      else delete card.priceOptions;
    }

    // Liste fuer jede Nummer mit Produkt: Auch eine einzige Version braucht ihre Adresse fuer
    // den Angebote-Knopf. Zum Auswaehlen zeigt die App erst ab zwei Versionen etwas an.
    if (produkte.length) {
      const motiveJeProdukt = new Map();
      for (const [id, s] of standard) {
        const p = s.produkt.idProduct;
        if (!motiveJeProdukt.has(p)) motiveJeProdukt.set(p, []);
        motiveJeProdukt.get(p).push(Z.motivIndex(id, nummer));
      }
      versionen[nummer] = [...produkte]
        .sort((a, b) => a.amount - b.amount || a.idProduct - b.idProduct)
        .map((p) => {
          benutzt.add(p.idExpansion);
          return versionsEintrag(p, motiveJeProdukt, pfade);
        });
    }
  }

  fs.writeFileSync(path.join(DATA, "cards.normalized.json"), JSON.stringify(cards, null, 2), "utf8");

  // Anzeigenamen (ein belegter Name aus der Tabelle ersetzt unseren erschlossenen) und
  // Ausgabeteile der Adressen - beide nur fuer Ausgaben, die in den Listen vorkommen
  const ausgabenNamen = {};
  const ausgabePfade = {};
  for (const id of [...benutzt].sort((a, b) => a - b)) {
    const eintrag = tabelle.get(id);
    ausgabenNamen[id] = eintrag?.name || ausgaben.get(id)?.label || `Ausgabe ${id}`;
    if (eintrag) ausgabePfade[id] = eintrag.pfad;
  }
  const jeName = new Map();
  for (const [id, name] of Object.entries(ausgabenNamen)) jeName.set(name, [...(jeName.get(name) || []), id]);
  for (const [name, ids] of jeName) {
    if (ids.length > 1) for (const id of ids) if (!name.includes("· Nr.")) ausgabenNamen[id] = `${name} · Nr. ${id}`;
  }
  fs.writeFileSync(
    path.join(DATA, "versions.json"),
    JSON.stringify({ asOf, ausgaben: ausgabenNamen, ausgabePfade, versionen }),
    "utf8",
  );

  // Wie viele Versionen fuehren direkt auf ihre Produktseite?
  const adressen = { alle: 0, seite: 0, auto: 0, autoSeite: 0, unsicher: 0 };
  const autoOhnePfad = new Map();
  for (const liste of Object.values(versionen)) {
    for (const e of liste) {
      const auto = Array.isArray(e[3]) && e[3].length > 0;
      const pfad = pfade.get(e[0]);
      const seite = !!ausgabePfade[e[1]] && !!A.produktTeil(pfad);
      adressen.alle++;
      if (seite) adressen.seite++;
      if (pfad && pfad.v === 0) adressen.unsicher++;
      if (auto) {
        adressen.auto++;
        if (seite) adressen.autoSeite++;
        if (!ausgabePfade[e[1]]) autoOhnePfad.set(e[1], (autoOhnePfad.get(e[1]) || 0) + 1);
      }
    }
  }

  const matched = cards.length - stats.ohnePreis;
  const pct = ((matched / cards.length) * 100).toFixed(1);
  const allgemein = [...ausgaben.values()].filter((a) => a.allgemein).length;
  console.log(`Cardmarket-Stand:        ${asOf}`);
  console.log(`Produkte gelesen:        ${productFile.products.length} (ohne Kartennummer: ${withoutNumber})`);
  console.log(`Ausgaben benannt:        ${ausgaben.size - allgemein} von ${ausgaben.size} (Rest: Promo-Sammlungen)`);
  console.log(`Hauptausgaben je Set:    ${ctx.haupt.size}`);
  console.log(`Karten mit Preis:        ${matched} von ${cards.length} (${pct} %)`);
  console.log(`  davon Zuordnung eindeutig : ${stats.eindeutig}`);
  console.log(`  normal + Alt-Art (Paar)   : ${stats.paar}`);
  console.log(`  unsicher                  : ${stats.unsicher}`);
  console.log(`  ohne Preis                : ${stats.ohnePreis}`);
  console.log(`Versionslisten:          ${Object.keys(versionen).length} Nummern, ${Object.values(versionen).reduce((s, v) => s + v.length, 0)} Versionen`);
  const anteil = (n, von) => `${n} von ${von} (${von ? ((n / von) * 100).toFixed(1) : "0.0"} %)`;
  console.log(`Mit Produktseite:        ${anteil(adressen.seite, adressen.alle)}`);
  console.log(`  automatische Versionen    : ${anteil(adressen.autoSeite, adressen.auto)}`);
  console.log(`  V-Nummer unsicher         : ${adressen.unsicher} (oeffnen die Versions-Uebersicht)`);
  console.log(`Ausgabe-Tabelle:         ${tabelle.size} Ausgaben mit Pfad, ${Object.keys(ausgabePfade).length} davon in den Listen`);
  if (autoOhnePfad.size) {
    const offen = [...autoOhnePfad].sort((a, b) => b[1] - a[1]).slice(0, 8);
    console.log(`  ohne Pfad, mit automatischen Versionen: ${offen.map(([id, n]) => `${id} ${ausgabenNamen[id]} (${n})`).join(", ")}`);
  }
  if (kollisionen.length) console.log(`  gleicher Kartenteil fuer verschiedene Namen, ohne Adresse: ${kollisionen.length} Produkte`);
  for (const f of tabellenFehler) console.warn(`  Tabelle, Zeile verworfen: ${f}`);
  for (const w of tabellenWarnungen) console.warn(`  Tabelle, Beleg pruefen: ${w}`);
}

module.exports = { pickPrice, versionsEintrag };

if (require.main === module) main();
