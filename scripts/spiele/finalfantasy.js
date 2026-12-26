// Final Fantasy Trading Card Game - Katalog und Preise.
//
// Karten: TCGCSV (taeglicher, frei angebotener Abzug des TCGplayer-Katalogs). Jede Fassung
//         einer Nummer ist dort ein eigenes Produkt mit eigenem Bild.
// Preise: Cardmarkets eigene Tagesdatei, mit eigenen Preisen fuer die Foil-Fassung.
//
// Nummern: "30-076L" ist Set, Nummer und Seltenheit. Nachdrucke tragen beide Nummern,
// "Re-137C/16-099C" oder "PR-012/3-045H" - vorn die des Drucks, hinten die der Karte. Gezaehlt
// wird im Deck nach der hinteren (Tournament Rules 6-1: "No more than three of the same
// numbered card"). Eine Full-Art-Karte traegt dieselbe Nummer wie die normale.
//
// Cardmarket nennt je Produkt nur Name, eine Nummer (meist die hintere) und Ausgabe. Gepaart wird
// deshalb je Ausgabe und Nummer nach Preisrang; geht es nicht auf, bekommt nur die Grundfassung
// einen Preis.
//
// Karten aus Starter-Decks liegen als Foil im Booster desselben Sets, bei TCGplayer sind das zwei
// Produkte. Hier ist es ein Druck mit beiden Fassungen. "Deck Exclusive" dagegen bleibt fuer sich:
// Diese Karten tragen zum Teil ein anderes Bild (3-133 Quina).

const G = require("./gemeinsam");

const TCGCSV = "https://tcgcsv.com/tcgplayer/24";
const FORMATE = [];
const FLAG = { ex: 1, limitBreak: 2 };
const ELEMENT = { Fire: "F", Ice: "I", Wind: "W", Earth: "E", Lightning: "L", Water: "A", Light: "H", Dark: "D" };

/** Sets, deren Name oder Tag nicht in den Daten steht. TCGplayer fuehrt Opus I und II erst ab Mai 2017. */
const EIGENE_SETS = {
  1: { datum: "2016-10-28" },
  2: { datum: "2017-03-24" },
  RE: { name: "Legacy Collection" },
  PR: { name: "Promos", datum: "2016-10-27" },
  A: { name: "Anniversary-Promos", datum: "2016-10-26" },
  B: { name: "Boss Decks", datum: "2016-10-25" },
  C: { name: "Kristall-Marker", datum: "2016-10-24" },
};

const wert = (p, name) => (p.extendedData || []).find((e) => e.name === name)?.value;

/**
 * "Re-137C/16-099C" -> {set: "RE", nr: "137", original: "16-099"}, "PR-9" -> {set: "PR",
 * nr: "009", original: "PR-009"}. Null, wenn keine Nummer zu erkennen ist.
 */
function leseNummer(roh) {
  const eine = (s) => {
    const m = /^(?:(RE|PR|P|A|B|C|W\d\d)-?|(\d{1,2})-)(\d{1,3})[A-Z]?$/.exec(s || "");
    if (!m) return null;
    const kopf = m[1] === "P" ? "PR" : m[1] || String(Number(m[2]));
    return { set: kopf, nr: m[3].padStart(3, "0") };
  };
  const [vorn, hinten] = String(roh || "").toUpperCase().replace(/\s+/g, "").replace(/-+/g, "-").split("/");
  const druck = eine(vorn);
  if (!druck) return null;
  const original = eine(hinten) || druck;
  return { ...druck, original: `${original.set}-${original.nr}` };
}

const FASSUNG_RE = /art|promo|reprint|sign|foil|noir|gold|\bjp\b|japan|stamp|winner|champion|deck|set|kit|version|edition|textured|participa|judge|anniversary|error|misprint|alternate|oversized/i;
/** TCGplayer haengt bei gleichen Namen die Seltenheit an; auf der Karte steht sie nicht. */
const SELTENHEIT_RE = /^(common|rare|hero|legend|starter|\d{1,3})$/i;
const NUMMER_IM_NAMEN = "(?:(?:Re|PR|P|A|B|C|W\\d\\d|\\d{1,2})-*\\d{1,3}[A-Z]?)(?:/(?:[A-Z\\d]{1,3}-)?\\d{1,3}[A-Z]?)?";
const NUR_NUMMER_RE = new RegExp(`^${NUMMER_IM_NAMEN}$`, "i");
const NUMMER_DAHINTER_RE = new RegExp(`\\s+-\\s+${NUMMER_IM_NAMEN}(?=\\s*(?:\\(|$))`, "i");
const MONATE = { January: "Januar", February: "Februar", March: "März", May: "Mai", June: "Juni", July: "Juli", October: "Oktober", December: "Dezember" };

/**
 * "Cloud LB - PR-160/22-120H (Full Art)" -> {name: "Cloud", zusatz: "Full Art", lb: true}.
 * Klammern, die zum Namen gehoeren - "Ifrit (XVI)" -, bleiben stehen.
 */
function zerlegeName(roh) {
  const zusaetze = [];
  let name = String(roh).replace(/\[([^[\]]*)\]/g, "($1)").replace(/\(([^()]*)\)/g, (ganz, klammer) => {
    const innen = klammer.trim();
    if (NUR_NUMMER_RE.test(innen) || SELTENHEIT_RE.test(innen)) return "";
    const tag = /^([A-Z][a-z]+) (20\d\d)$/.exec(innen); // Turnier-Promo eines Monats
    if (!tag && !FASSUNG_RE.test(innen)) return ganz;
    zusaetze.push(tag ? `${MONATE[tag[1]] || tag[1]} ${tag[2]}` : innen);
    return "";
  });
  name = name.replace(NUMMER_DAHINTER_RE, "").replace(/\s+/g, " ").trim();
  let ex = false;
  let lb = false;
  name = name.replace(/\s+(EX|LB)(?=\s|$)|\s+ex$/g, (_, was) => {
    was === "LB" ? (lb = true) : (ex = true);
    return "";
  });
  return { name: name.replace(/\s+-$/, ""), zusatz: zusaetze.join(", "), ex, lb };
}

/** Name ohne Klammern und Artikel, zum Vergleichen: "The Crystal Exarch" ist "Crystal Exarch". */
const kern = (name) => G.norm(name.replace(/\([^()]*\)/g, "").replace(/^The\s+/i, ""));

/** Zu welchem Set eine TCGplayer-Gruppe gehoert: das haeufigste ihrer Nummern. */
function heimatSet(gruppe) {
  const je = new Map();
  for (const f of gruppe.fassungen) je.set(f.nummer.set, (je.get(f.nummer.set) || 0) + 1);
  const [beste] = [...je].sort((a, b) => b[1] - a[1]);
  return beste && beste[1] * 2 > gruppe.fassungen.length ? beste[0] : null;
}

function leseGruppen(gruppen) {
  const gelesen = gruppen
    .map(({ gruppe, produkte, preise }) => {
      const je = new Map();
      for (const p of preise || []) {
        if (!je.has(p.productId)) je.set(p.productId, {});
        je.get(p.productId)[p.subTypeName] = p.marketPrice ?? p.midPrice ?? 0;
      }
      const g = { ...gruppe, fassungen: [] };
      for (const p of produkte) {
        const nummer = leseNummer(wert(p, "Number"));
        if (!nummer) continue;
        const usd = je.get(p.productId) || {};
        g.fassungen.push({ p, g, nummer, ...zerlegeName(p.name), usd, arten: ("Normal" in usd ? 1 : 0) | ("Foil" in usd ? 2 : 0) });
      }
      g.heimat = heimatSet(g);
      return g;
    })
    .filter((g) => g.fassungen.length);
  return mitStarterKarten(gelesen);
}

/** Fuehrt die Karten der Starter-Decks mit den gleichen Karten aus dem Booster zusammen. */
function mitStarterKarten(gruppen) {
  const istStarter = (g) => /starter/i.test(g.name);
  const imBooster = new Map();
  for (const g of gruppen) {
    if (istStarter(g)) continue;
    for (const f of g.fassungen) {
      const k = `${f.nummer.set}-${f.nummer.nr}`;
      if (g.heimat === f.nummer.set && !f.zusatz && !imBooster.has(k)) imBooster.set(k, f);
    }
  }
  for (const g of gruppen) {
    if (!istStarter(g)) continue;
    g.fassungen = g.fassungen.filter((f) => {
      const b = f.zusatz || g.heimat !== f.nummer.set ? null : imBooster.get(`${f.nummer.set}-${f.nummer.nr}`);
      if (!b || kern(b.name) !== kern(f.name)) return true;
      b.arten |= f.arten;
      b.auch = [...(b.auch || []), f.p.productId];
      return false;
    });
  }
  return gruppen.filter((g) => g.fassungen.length);
}

const istFullArt = (f) => /full art/i.test(f.zusatz);
const istSigniert = (f) => /sign/i.test(f.zusatz);
const fassungsRang = (f) => (istSigniert(f) ? 2 : 0) + (istFullArt(f) ? 1 : 0);

/** Preis eines Produkts. Bei jungen Sets steht der Trend manchmal noch auf 2 Cent, waehrend das
 *  guenstigste Angebot 10 Euro kostet - dann gilt der Durchschnitt oder das Angebot. */
function preisVon(eintrag, zusatz = "") {
  const p = G.preisAus(eintrag, zusatz);
  const low = eintrag?.["low" + zusatz];
  if (p === null || !(low > 0) || p * 2 >= low) return p;
  const avg = eintrag["avg" + zusatz];
  return Math.round((avg * 2 >= low ? avg : low) * 100) / 100;
}

const nurFoil = (eintrag) => !(eintrag?.trend > 0) && !(eintrag?.avg > 0);

/** Cardmarkets Produkte je Ausgabe und Nummer. */
function produkteJeAusgabe(cm) {
  const je = new Map();
  for (const p of cm.produkte) {
    const n = leseNummer(/\(([^()]+)\)\s*$/.exec(p.name)?.[1]);
    if (!n) continue;
    if (!je.has(p.idExpansion)) je.set(p.idExpansion, new Map());
    const ausgabe = je.get(p.idExpansion);
    if (!ausgabe.has(n.original)) ausgabe.set(n.original, []);
    ausgabe.get(n.original).push(p);
  }
  return je;
}

/** Die Ausgabe auf Cardmarket, die die meisten Nummern der Gruppe fuehrt - mindestens die Haelfte. */
function ausgabeFuer(gruppe, je) {
  const nummern = new Set(gruppe.fassungen.map((f) => f.nummer.original));
  let beste = null;
  let meiste = nummern.size / 2;
  for (const [id, ausgabe] of je) {
    let n = 0;
    for (const nr of nummern) if (ausgabe.has(nr)) n++;
    if (n > meiste) [beste, meiste] = [id, n];
  }
  return beste;
}

/** Fassung -> Cardmarkets Produktnummer. */
function ordneZu(gruppen, cm) {
  const je = produkteJeAusgabe(cm);
  const zusammen = new Map(); // "Ausgabe|Nummer" -> Fassungen
  for (const g of gruppen) {
    const id = ausgabeFuer(g, je);
    if (id === null) continue;
    for (const f of g.fassungen) {
      // Vereinzelt fuehrt Cardmarket einen Nachdruck unter der vorderen Nummer: "Samurai (26-008)"
      const vorn = `${f.nummer.set}-${f.nummer.nr}`;
      const k = `${id}|${je.get(id).has(f.nummer.original) ? f.nummer.original : vorn}`;
      if (!zusammen.has(k)) zusammen.set(k, []);
      zusammen.get(k).push(f);
    }
  }
  const zu = new Map();
  for (const [k, fassungen] of zusammen) {
    const [id, nr] = k.split("|");
    const produkte = je.get(Number(id)).get(nr);
    if (!produkte) continue;
    const teuer = (p) => {
      const e = cm.preise.get(p.idProduct);
      return preisVon(e, "-foil") ?? preisVon(e) ?? 0;
    };
    const ps = [...produkte].sort(
      (a, b) => nurFoil(cm.preise.get(a.idProduct)) - nurFoil(cm.preise.get(b.idProduct)) || teuer(a) - teuer(b) || a.idProduct - b.idProduct,
    );
    const fs = [...fassungen].sort(
      (a, b) => fassungsRang(a) - fassungsRang(b) || (a.usd.Foil || a.usd.Normal || 0) - (b.usd.Foil || b.usd.Normal || 0) || a.p.productId - b.p.productId,
    );
    if (ps.length === fs.length) fs.forEach((f, i) => zu.set(f, ps[i].idProduct));
    else if (fassungsRang(fs[0]) === 0) zu.set(fs[0], ps[0].idProduct);
  }
  // Bleibt von einer Nummer genau eine Sonderfassung und genau ein Produkt uebrig, gehoeren sie
  // zusammen - Cardmarket fuehrt sie nur in einer anderen Ausgabe (Promos)
  const vergeben = new Set(zu.values());
  const frei = new Map();
  for (const ausgabe of je.values()) {
    for (const [nr, produkte] of ausgabe) {
      for (const p of produkte) if (!vergeben.has(p.idProduct)) frei.set(nr, [...(frei.get(nr) || []), p]);
    }
  }
  const offen = new Map();
  for (const f of gruppen.flatMap((g) => g.fassungen)) {
    if (!zu.has(f)) offen.set(f.nummer.original, [...(offen.get(f.nummer.original) || []), f]);
  }
  for (const [nr, [f, ...weitere]] of offen) {
    const [p, ...rest] = frei.get(nr) || [];
    if (!p || rest.length || weitere.length || !f.zusatz) continue;
    if (kern(f.name) === kern(p.name)) zu.set(f, p.idProduct);
  }
  return zu;
}

/** Alle Fassungen je Druck ("30-076"), die Grundfassung zuerst, auf ihren festen Plaetzen. */
function drucke(gruppen, vorher) {
  const fest = G.festePlaetze(vorher);
  const je = new Map();
  for (const g of gruppen) {
    for (const f of g.fassungen) {
      const k = `${f.nummer.set}-${f.nummer.nr}`;
      if (!je.has(k)) je.set(k, []);
      je.get(k).push(f);
    }
  }
  for (const [k, liste] of je) {
    const fremd = (f) => (f.g.heimat === f.nummer.set ? 0 : 1);
    liste.sort(
      (a, b) => fremd(a) - fremd(b) || fassungsRang(a) - fassungsRang(b) || Boolean(a.zusatz) - Boolean(b.zusatz) ||
        (a.g.publishedOn || "").localeCompare(b.g.publishedOn || "") || a.p.productId - b.p.productId,
    );
    const platz = (f) => [f.p.productId, ...(f.auch || [])].map((id) => fest.get(`${k}|${id}`)).find((n) => n !== undefined);
    je.set(k, G.aufPlaetze(liste, platz));
  }
  return je;
}

/** "Deck Exclusive Cards" -> "Deck Exclusive", als Name eines Motivs. */
const gruppenName = (g) => (/^FF: Promo/.test(g.name) ? "Promo" : g.name.replace(/ Cards$/, ""));

const zahl = (p, name) => parseInt(wert(p, name) || "0", 10) || 0;

function typVon(p) {
  const art = wert(p, "CardType") || "Marker";
  const text = [art, wert(p, "Job"), wert(p, "Category")?.replace(/;/g, " / ")].filter(Boolean).join(" · ");
  return [text, art.toUpperCase()];
}

/** [gruppen]: [{gruppe, produkte, preise}] von TCGCSV. [vorher]: letzter Katalog oder null. */
function baueKatalog(roh, cm, vorher = null) {
  const gruppen = leseGruppen(roh);
  const zu = ordneZu(gruppen, cm);
  const jeDruck = drucke(gruppen, vorher);
  const frueher = new Map(
    Object.entries(vorher?.karten || {}).flatMap(([set, karten]) => karten.map((k) => [`${set}-${k[0]}`, k[4]])),
  );

  // Spielkarten nach der hinteren Nummer. Steht unter einer Nummer einmal ein ganz anderer Name,
  // ist es ein Fehler in den Quelldaten - dann zaehlt diese Fassung als eigene Karte.
  const typen = new G.Tabelle();
  const spielkarten = [];
  const karteVon = new Map();
  const vergeben = new Set();
  const alle = [...jeDruck.values()].flat().filter(Boolean);
  // Zuerst die Fassung aus dem Set, in dem die Karte erschienen ist: Sie nennt Name und Werte
  const eigen = (f) => (`${f.nummer.set}-${f.nummer.nr}` === f.nummer.original ? 0 : 1);
  const guete = (f) => eigen(f) * 4 + (f.g.heimat === f.nummer.set ? 0 : 2) + (wert(f.p, "CardType") ? 0 : 1);
  for (const f of [...alle].sort((a, b) => guete(a) - guete(b))) {
    const schluessel = `${f.nummer.original}|${kern(f.name)}`;
    if (karteVon.has(schluessel)) {
      const k = spielkarten[karteVon.get(schluessel)];
      k[7] |= (f.ex ? FLAG.ex : 0) | (f.lb ? FLAG.limitBreak : 0);
      continue;
    }
    const lb = f.lb || /Limit Break\s*[-—–]+\s*\d/i.test(wert(f.p, "Description") || "");
    const elemente = String(wert(f.p, "Element") || "").split(/[;/]/).map((e) => ELEMENT[e.trim()] || "").join("");
    karteVon.set(schluessel, spielkarten.length);
    spielkarten.push([
      f.name, 0, typen.nr(typVon(f.p)), elemente, 0, zahl(f.p, "Cost"), 0, (f.ex ? FLAG.ex : 0) | (lb ? FLAG.limitBreak : 0), 0,
      vergeben.has(f.nummer.original) ? "" : f.nummer.original, zahl(f.p, "Power"),
    ]);
    vergeben.add(f.nummer.original);
  }

  const jeSet = new Map();
  const heimat = new Map();
  for (const g of gruppen) {
    if (!g.heimat) continue;
    const bisher = heimat.get(g.heimat);
    if (!bisher || g.fassungen.length > bisher.fassungen.length) heimat.set(g.heimat, g);
  }
  for (const [druck, liste] of jeDruck) {
    const [code, nr] = druck.split("-");
    if (!jeSet.has(code)) {
      const g = heimat.get(code);
      const fest = EIGENE_SETS[code] || {};
      jeSet.set(code, { name: fest.name || g?.name || code, datum: fest.datum || g?.publishedOn?.slice(0, 10) || "", karten: [] });
    }
    const gesehen = new Map();
    liste.forEach((f, i) => {
      if (!f) return;
      const eigenNr = `${nr}${G.altEndung(i)}`;
      const karte = karteVon.get(`${f.nummer.original}|${kern(f.name)}`);
      const klammer = /\(([^()]*)\)$/.exec(f.name)?.[1];
      let name = i === 0 ? "" : f.zusatz || (f.g.heimat === code ? klammer || "Weitere Fassung" : gruppenName(f.g));
      if (name && f.zusatz && f.g !== heimat.get(code) && gesehen.has(`${karte}|${name}`)) name = `${name} (${gruppenName(f.g)})`;
      const schon = gesehen.get(`${karte}|${name}`) || 0;
      gesehen.set(`${karte}|${name}`, schon + 1);
      if (name && schon) name = `${name} ${schon + 1}`;
      // Eine Fassung verschwindet nie wieder: An ihr haengt die ID in den Sammlungen
      const arten = (f.arten || (istFullArt(f) ? 2 : 1)) | (frueher.get(`${code}-${eigenNr}`) || 0);
      jeSet.get(code).karten.push([
        eigenNr, karte, wert(f.p, "Rarity") || "", String(f.p.productId), arten,
        zu.get(f) || 0, 0, "", 0, name,
      ]);
    });
  }

  const reihenfolge = [...jeSet].sort((a, b) => b[1].datum.localeCompare(a[1].datum) || a[0].localeCompare(b[0]));
  return {
    v: 1,
    spiel: "ff",
    bild: "https://tcgplayer-cdn.tcgplayer.com/product/{x}_in_1000x1000.jpg",
    klein: "https://tcgplayer-cdn.tcgplayer.com/product/{x}_200w.jpg",
    sets: reihenfolge.map(([code, s]) => [code, s.name, s.datum, 0]),
    typen: typen.liste,
    gruppen: spielkarten,
    karten: Object.fromEntries(reihenfolge.map(([code, s]) => [code, s.karten.sort(G.motivFolge)])),
  };
}

/** Preis je Karten-ID, "-FOIL" fuer die Foil-Fassung einer Karte, die es auch normal gibt. */
function preiseFuer(katalog, cm) {
  const preise = {};
  for (const [code, karten] of Object.entries(katalog.karten)) {
    for (const [nr, , , , arten, idProduct] of karten) {
      const eintrag = cm.preise.get(idProduct);
      if (!eintrag) continue;
      const id = `${code}-${nr}`;
      const foil = preisVon(eintrag, "-foil");
      const normal = preisVon(eintrag);
      if (arten === 2) {
        if (foil ?? normal) preise[id] = foil ?? normal;
        continue;
      }
      if (normal) preise[id] = normal;
      if (arten & 2 && foil) preise[`${id}-FOIL`] = foil;
    }
  }
  return preise;
}

const lade = async (cm, vorher) => baueKatalog(await G.ladeTcgcsv(TCGCSV), cm, vorher);

module.exports = { id: "ff", idCardmarket: 9, verlaufAbCent: 0, FORMATE, FLAG, leseNummer, zerlegeName, preisVon, leseGruppen, ordneZu, baueKatalog, preiseFuer, lade };
