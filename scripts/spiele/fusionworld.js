// Dragon Ball Super: Fusion World - Katalog, Preise und Cardmarket-Versionen.
//
// Karten: TCGCSV (taeglicher, frei angebotener Abzug des TCGplayer-Katalogs). Jede Fassung
//         einer Nummer ist dort ein eigenes Produkt mit eigenem Bild.
// Preise: Cardmarkets eigene Tagesdatei. Dort stecken Fusion World und die aelteren Masters
//         zusammen in einem Spiel; Fusion World ist am Namenszusatz zu erkennen.
//
// Cardmarket nennt je Produkt nur Name, Nummer und Ausgabe - welche Fassung es ist, nicht.
// Gepaart wird deshalb nur, wo es aufgeht: gleiche Ausgabe, gleich viele Fassungen, dann nach
// Preisrang. Sonst bekommt nur die Grundfassung einen Preis (das guenstigste Produkt der
// Hauptausgabe), und die App bietet alle Versionen zum Auswaehlen an.

const G = require("./gemeinsam");
const Z = require("../cardmarket-zuordnung");
const { adressTeil } = require("../cardmarket-adressen");

const TCGCSV = "https://tcgcsv.com/tcgplayer/80";
const FORMATE = [];
const FLAG = {};
const NUMMER_RE = /\(((?:F[BSP]|S[BT]|E)\d{0,2})-(\d{2,3})\)/;
const FARBE = { Red: "R", Blue: "U", Green: "G", Yellow: "Y", Black: "B" };

const wert = (p, name) => (p.extendedData || []).find((e) => e.name === name)?.value;

/** "Son Goku - FB01-001 (Alternate Art)" -> {name: "Son Goku", zusatz: "Alternate Art"} */
function zerlegeName(name, nummer) {
  const zusaetze = [];
  let rest = String(name);
  for (;;) {
    const m = /\s*\(([^()]*)\)\s*$/.exec(rest);
    if (!m) break;
    if (m[1] !== nummer) zusaetze.unshift(m[1]);
    rest = rest.slice(0, m.index);
  }
  rest = rest.replace(new RegExp(`\\s*-?\\s*${nummer}\\b`), "").trim();
  return { name: rest || String(name), zusatz: zusaetze.join(", ") };
}

/** Wie eine Fassung heisst, die keinen eigenen Zusatz hat, aber nicht im Stammset steckt. */
function gruppenZusatz(g) {
  const kuerzel = g.abbreviation || "";
  if (/_(PR|RE)$/.test(kuerzel) && !kuerzel.startsWith("DBSFW")) return "Release Event";
  if (/_AR$/.test(kuerzel)) return "Nachdruck";
  return g.name;
}

/**
 * Alle Fassungen je Nummer, die Grundfassung zuerst.
 *
 * [fest]: Map "Nummer|Produkt" -> Platz aus dem letzten Stand. Der Platz ist Teil der
 * Karten-ID ("-ALT2") und steht so in den Sammlungen - einmal vergeben, bleibt er. Neue
 * Fassungen kommen hinten dazu. Der Preis darf die Folge deshalb nie bestimmen.
 */
function fassungenJeNummer(gruppen, fest = new Map()) {
  const je = new Map();
  for (const { gruppe, produkte, preise } of gruppen) {
    const usd = new Map();
    for (const p of preise || []) {
      const x = p.marketPrice ?? p.midPrice;
      if (x > 0) usd.set(p.productId, Math.min(x, usd.get(p.productId) ?? Infinity));
    }
    for (const p of produkte) {
      const nummer = wert(p, "Number");
      if (!/^[A-Z]{1,2}\d{0,2}-\d{2,3}$/.test(nummer || "")) continue;
      const { name, zusatz } = zerlegeName(p.name, nummer);
      if (!je.has(nummer)) je.set(nummer, []);
      je.get(nummer).push({ p, gruppe, name, zusatz, usd: usd.get(p.productId) ?? null });
    }
  }
  for (const [nummer, liste] of je) {
    const stamm = nummer.split("-")[0];
    const rang = (f) =>
      (f.gruppe.abbreviation === stamm ? 0 : 10) + (f.zusatz ? 1 : 0) + (/_(PR|RE|AR|TPR)$/.test(f.gruppe.abbreviation || "") ? 5 : 0);
    liste.sort(
      (a, b) => rang(a) - rang(b) || (a.gruppe.publishedOn || "").localeCompare(b.gruppe.publishedOn || "") ||
        a.p.productId - b.p.productId,
    );
    const platz = (f) => fest.get(`${nummer}|${f.p.productId}`);
    const bekannte = liste.filter((f) => platz(f) !== undefined);
    if (!bekannte.length) continue;
    const folge = [];
    for (const f of bekannte) folge[platz(f)] = f;
    for (const f of liste) if (platz(f) === undefined) folge.push(f);
    je.set(nummer, folge); // darf Luecken haben: verschwundene Fassungen geben ihren Platz nicht frei
  }
  return je;
}

/** Zu jeder Gruppe die Cardmarket-Ausgabe: der Booster selbst oder sein Release-Event-Pack. */
function ausgabeFuer(gruppe, haupt, ausgaben) {
  const kuerzel = gruppe.abbreviation || "";
  if (haupt.has(kuerzel)) return haupt.get(kuerzel);
  const m = /^(\w+)_(PR|RE)$/.exec(kuerzel);
  if (!m) return null;
  for (const [id, a] of ausgaben) {
    if (a.staemme.some((s) => new RegExp(`^(Pre-Release|Release Event) Pack - ${m[1]}\\b`).test(s))) return id;
  }
  return null;
}

function ordneZu(fassungen, produkte, haupt, ausgaben, stamm) {
  const zu = new Map(); // Platz der Fassung -> Produkt
  const jeAusgabe = new Map();
  fassungen.forEach((f, i) => {
    if (!f) return;
    const id = ausgabeFuer(f.gruppe, haupt, ausgaben);
    if (id === null) return;
    if (!jeAusgabe.has(id)) jeAusgabe.set(id, []);
    jeAusgabe.get(id).push(i);
  });
  const nachPreis = (a, b) => a.amount - b.amount || a.idProduct - b.idProduct;
  for (const [id, plaetze] of jeAusgabe) {
    const ps = produkte.filter((p) => p.idExpansion === id).sort(nachPreis);
    const bekannt = plaetze.every((i) => fassungen[i].usd !== null);
    const mitGrund = plaetze.length === 2 && plaetze.includes(0);
    if (ps.length === plaetze.length && (ps.length === 1 || bekannt || mitGrund)) {
      const folge = [...plaetze].sort((a, b) => (bekannt ? fassungen[a].usd - fassungen[b].usd : a - b));
      folge.forEach((i, n) => zu.set(i, ps[n]));
    }
  }
  if (!zu.has(0)) {
    const belegt = new Set([...zu.values()].map((p) => p.idProduct));
    const frei = produkte.filter((p) => !belegt.has(p.idProduct) && !ausgaben.get(p.idExpansion)?.zusatz).sort(nachPreis);
    const inHaupt = frei.filter((p) => p.idExpansion === haupt.get(stamm));
    const p = inHaupt[0] || frei[0];
    if (p) zu.set(0, p);
  }
  return zu;
}

/** Plaetze aus dem letzten Katalog, fuer [fassungenJeNummer]. */
function festePlaetze(katalog) {
  const fest = new Map();
  for (const [stamm, karten] of Object.entries(katalog?.karten || {})) {
    for (const [nr, , , produkt] of karten) fest.set(`${stamm}-${nr.split("-")[0]}|${produkt}`, altNr(nr));
  }
  return fest;
}

/**
 * [gruppen]: [{gruppe, produkte, preise}] von TCGCSV. [cm]: Cardmarket inkl. nonsingles.
 * [vorher]: der zuletzt veroeffentlichte Katalog oder null.
 */
function baue(gruppen, cm, vorher = null) {
  const einzeln = cm.produkte
    .filter((p) => /\[Fusion World\]/i.test(p.name))
    .map((p) => ({ ...p, voll: p.name, name: p.name.replace(/\s*\[Fusion World\]/i, "") }));
  const versiegelt = (cm.nonsingles || []).map((p) => ({ ...p, name: p.name.replace(/\s*\[Fusion World\]/i, "") }));
  const ausgaben = Z.ausgabenBenennen(einzeln, versiegelt, NUMMER_RE);
  const haupt = Z.hauptAusgaben(einzeln, ausgaben, NUMMER_RE);

  const produkteJe = new Map();
  for (const p of einzeln) {
    const m = NUMMER_RE.exec(p.name);
    const amount = m && G.preisAus(cm.preise.get(p.idProduct));
    if (!amount) continue;
    const nummer = `${m[1]}-${m[2]}`;
    if (!produkteJe.has(nummer)) produkteJe.set(nummer, []);
    produkteJe.get(nummer).push({ idProduct: p.idProduct, idExpansion: p.idExpansion, amount, karte: adressTeil(p.voll) });
  }

  const typen = new G.Tabelle();
  const spielkarten = [];
  const jeSet = new Map();
  const versionen = {};
  const preise = {};
  const benutzt = new Set();
  const setNamen = new Map(
    gruppen.filter(({ gruppe }) => /^[A-Z]{2}\d{2}$/.test(gruppe.abbreviation || "")).map(({ gruppe }) => [gruppe.abbreviation, gruppe]),
  );

  for (const [nummer, liste] of fassungenJeNummer(gruppen, festePlaetze(vorher))) {
    const [stamm] = nummer.split("-");
    const vorhanden = liste.filter(Boolean);
    const daten = vorhanden.find((f) => wert(f.p, "CardType")) || vorhanden[0];
    const typ = wert(daten.p, "CardType") || "Energy Marker";
    const kosten = parseInt(wert(daten.p, "Cost") || "0", 10) || 0;
    const farben = String(wert(daten.p, "Color") || "").split(/[;/]/).map((f) => FARBE[f.trim()] || "").join("");
    const merkmale = String(wert(daten.p, "Character Traits") || wert(daten.p, "Special Traits") || "").replace(/\s*;\s*/g, " / ").trim();
    const platz = spielkarten.length;
    spielkarten.push([
      daten.name, 0, typen.nr([merkmale ? `${typ} · ${merkmale}` : typ, typ.toUpperCase()]), farben, 0, kosten, 0, 0, 0, nummer,
      parseInt(wert(daten.p, "Power") || "0", 10) || 0,
    ]);

    const produkte = produkteJe.get(nummer) || [];
    const zu = ordneZu(liste, produkte, haupt, ausgaben, stamm);
    if (!jeSet.has(stamm)) {
      const g = setNamen.get(stamm);
      const name = g?.name || { FP: "Promos", E: "Energiemarker" }[stamm] || (stamm.startsWith("E") ? `Energiemarker ${stamm}` : stamm);
      jeSet.set(stamm, { name, datum: g ? g.publishedOn.slice(0, 10) : "2024-02-16", karten: [] });
    }
    const gesehen = new Map();
    liste.forEach((f, i) => {
      const id = `${nummer}${i === 0 ? "" : i === 1 ? "-ALT" : `-ALT${i}`}`;
      const p = zu.get(i);
      if (p) preise[id] = p.amount;
      let name = i === 0 ? "" : f.zusatz || gruppenZusatz(f.gruppe);
      const schon = gesehen.get(name) || 0;
      gesehen.set(name, schon + 1);
      if (name && schon) name = `${name} (${f.gruppe.name})`;
      jeSet.get(stamm).karten.push([
        id.slice(stamm.length + 1), platz, wert(f.p, "Rarity") || "", String(f.p.productId), 1, p?.idProduct || 0, 0, "", 0, name,
      ]);
    });

    if (produkte.length) {
      const motive = new Map();
      for (const [i, p] of zu) motive.set(p.idProduct, [...(motive.get(p.idProduct) || []), i]);
      versionen[nummer] = [...produkte]
        .sort((a, b) => a.amount - b.amount || a.idProduct - b.idProduct)
        .map((p) => {
          benutzt.add(p.idExpansion);
          // V-Nummer 0: Cardmarkets Produktadresse traegt hier noch die Seltenheit
          // ("...-V2-Leader"), die steht in keiner Datei - die App oeffnet die Uebersicht
          return [p.idProduct, p.idExpansion, Math.round(p.amount * 100), motive.get(p.idProduct) || [], p.karte, 0];
        });
    }
  }

  const reihenfolge = [...jeSet].sort((a, b) => b[1].datum.localeCompare(a[1].datum) || a[0].localeCompare(b[0]));
  const folge = (a, b) => G.nummernFolge(a[0].split("-")[0], b[0].split("-")[0]) || altNr(a[0]) - altNr(b[0]);
  const katalog = {
    v: 1,
    spiel: "fw",
    bild: "https://tcgplayer-cdn.tcgplayer.com/product/{x}_in_1000x1000.jpg",
    klein: "https://tcgplayer-cdn.tcgplayer.com/product/{x}_200w.jpg",
    sets: reihenfolge.map(([code, s]) => [code, s.name, s.datum, 0]),
    typen: typen.liste,
    gruppen: spielkarten,
    karten: Object.fromEntries(reihenfolge.map(([code, s]) => [code, s.karten.sort(folge)])),
  };
  const namen = Object.fromEntries([...benutzt].sort((a, b) => a - b).map((id) => [id, (ausgaben.get(id)?.label || `Ausgabe ${id}`).replace("Sonderausgabe FP", "Promos")]));
  return { katalog, preise, versionen: { asOf: cm.asOf, ausgaben: namen, ausgabePfade: {}, versionen } };
}

/** "001" -> 0, "001-ALT" -> 1, "001-ALT4" -> 4 */
function altNr(nr) {
  const m = /-ALT(\d*)$/.exec(nr);
  return m ? Number(m[1] || 1) : 0;
}

async function lade(cm, vorher) {
  const [uebersicht, versiegelt] = await Promise.all([
    G.holeJson(`${TCGCSV}/groups`),
    G.holeJson("https://downloads.s3.cardmarket.com/productCatalog/productList/products_nonsingles_13.json"),
  ]);
  const gruppen = [];
  // Nacheinander mit kurzer Pause: Der Dienst ist kostenlos und bittet um Zurueckhaltung
  for (const gruppe of uebersicht.results) {
    const produkte = (await G.holeJson(`${TCGCSV}/${gruppe.groupId}/products`)).results;
    await G.sleep(100);
    const preise = (await G.holeJson(`${TCGCSV}/${gruppe.groupId}/prices`)).results;
    await G.sleep(100);
    gruppen.push({ gruppe, produkte, preise });
  }
  return baue(gruppen, { ...cm, nonsingles: versiegelt.products }, vorher);
}

module.exports = { id: "fw", idCardmarket: 13, verlaufAbCent: 0, FORMATE, FLAG, NUMMER_RE, zerlegeName, fassungenJeNummer, festePlaetze, ordneZu, baue, lade };
