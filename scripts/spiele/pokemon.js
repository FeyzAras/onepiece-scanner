// Pokemon-Sammelkartenspiel - Katalog und Preise.
//
// Karten: die offene Datenbank von TCGdex (MIT-Lizenz), als ein Archiv geladen statt mit
//         23.000 Einzelabfragen. Sie nennt Cardmarkets Produktnummern und deutsche Namen.
// Preise: Cardmarkets eigene Tagesdatei.
//
// Nicht enthalten: Karten, die es nur auf Japanisch gibt, und das Handyspiel "Pocket".

const zlib = require("zlib");
const G = require("./gemeinsam");
const { leseObjekt, ausTar } = require("./ts-literal");

const ARCHIV = "https://codeload.github.com/tcgdex/cards-database/tar.gz/refs/heads/master";

const FORMATE = ["standard", "expanded"];
const FLAG = { basis: 1, standardenergie: 2, assSpec: 4, strahlend: 8 };

const FARBE = {
  Grass: "G", Fire: "R", Water: "W", Lightning: "L", Psychic: "P", Fighting: "F",
  Darkness: "D", Metal: "M", Fairy: "Y", Dragon: "N", Colorless: "C",
};

const text = (x) => (typeof x === "string" ? x : x?.en ?? null);

/** "Trainer – Supporter" und die Kategorie, nach der die App gruppiert. */
function typVon(k) {
  if (k.category === "Energy") {
    return k.energyType === "Special" ? ["Spezial-Energie", "ENERGY"] : ["Basis-Energie", "ENERGY"];
  }
  if (k.category === "Trainer") {
    const art = k.trainerType || "Trainer";
    const kat = { Supporter: "SUPPORTER", Item: "ITEM", Tool: "TOOL", Stadium: "STADIUM" }[art] || "TRAINER";
    return [`Trainer – ${art}`, kat];
  }
  return [`Pokémon – ${k.stage || "Basic"}`, "POKEMON"];
}

/**
 * Woran zwei Drucke als dieselbe Spielkarte zu erkennen sind. Bei Trainern und Energien reicht
 * der Name; Pokemon heissen oft gleich und koennen Verschiedenes - da zaehlen KP und Attacken mit.
 */
function spielSchluessel(k) {
  const name = text(k.name);
  if (k.category !== "Pokemon") return name;
  const angriffe = (k.attacks || []).map((a) => `${text(a.name)}:${a.damage ?? ""}`);
  const faehigkeiten = (k.abilities || []).map((a) => text(a.name));
  return [name, k.hp || 0, ...faehigkeiten, ...angriffe].join("|");
}

/**
 * Grundfassung und Reverse Holo einer Karte, mit ihren Cardmarket-Nummern.
 * Stempel, Fehldrucke und Uebergroessen bleiben aussen vor.
 */
function fassungen(k) {
  const eigene = k.thirdParty?.cardmarket || 0;
  if (!Array.isArray(k.variants)) {
    const v = k.variants || {};
    return { id: eigene, idFoil: eigene, foil: !!v.reverse && (v.normal !== false || !!v.holo) };
  }
  const schlicht = k.variants.filter(
    (v) => (!v.size || v.size === "standard") && !v.stamp?.length && (!v.subtype || v.subtype === "unlimited"),
  );
  const nummer = (v) => v?.thirdParty?.cardmarket || eigene;
  const liste = schlicht.length ? schlicht : k.variants;
  const grund = liste.find((v) => v.type === "normal" && !v.foil) || liste.find((v) => v.type === "holo") || liste[0];
  const reverse = liste.find((v) => v.type === "reverse" && !v.foil);
  return { id: nummer(grund), idFoil: nummer(reverse), foil: !!reverse && grund !== reverse };
}

/** Liest das Archiv. Gibt { serien, sets, karten } zurueck, Schluessel sind die Pfade im Archiv. */
function leseArchiv(tar) {
  const serien = new Map();
  const sets = new Map();
  const karten = [];
  const legal = { standard: new Set(), gesperrt: new Set(), serien: new Set() };
  let fehler = 0;
  ausTar(tar, (pfad, inhalt) => {
    const teile = pfad.split("/").slice(1);
    if (teile.join("/") === "meta/legals.ts") {
      const t = inhalt.toString("utf8");
      const bereich = (name) => t.slice(t.indexOf(`const ${name}`));
      const standard = leseObjekt(bereich("standard"));
      const erweitert = leseObjekt(bereich("expanded"));
      for (const m of standard.includes?.regulationMark || []) legal.standard.add(m);
      for (const s of erweitert.includes?.series || []) legal.serien.add(s);
      for (const c of erweitert.excludes?.cards || []) legal.gesperrt.add(c);
      return;
    }
    if (teile[0] !== "data" || !pfad.endsWith(".ts") || teile.length > 4) return;
    const schluessel = teile.slice(1).join("/").slice(0, -3);
    try {
      const o = leseObjekt(inhalt.toString("utf8"));
      if (teile.length === 2) serien.set(schluessel, o);
      else if (teile.length === 3) sets.set(schluessel, o);
      else karten.push({ set: teile.slice(1, 3).join("/"), nr: decodeURIComponent(teile[3].slice(0, -3)), k: o });
    } catch {
      fehler++;
    }
  });
  return { serien, sets, karten, legal, fehler };
}

function baueKatalog({ serien, sets, karten, legal }) {
  const typen = new G.Tabelle();
  const gruppen = [];
  const gruppeVon = new Map();
  const jeSet = new Map();

  for (const { set, nr, k } of karten) {
    const s = sets.get(set);
    const serie = serien.get(set.split("/")[0]);
    const name = text(k.name);
    if (!s?.id || !serie?.id || serie.id === "tcgp" || !name || !nr) continue;
    const code = s.id.replace(/-/g, "_").toUpperCase();
    const f = fassungen(k);
    const schluessel = spielSchluessel(k);

    let bits = 0;
    if (k.regulationMark && legal.standard.has(k.regulationMark)) bits |= 1;
    if (legal.serien.has(serie.id) && !legal.gesperrt.has(`${s.id}-${nr}`)) bits |= 2;
    const basisenergie = k.category === "Energy" && k.energyType !== "Special";
    if (basisenergie) bits = 3;

    if (!gruppeVon.has(schluessel)) {
      let flags = 0;
      if (k.category === "Pokemon" && (!k.stage || k.stage === "Basic")) flags |= FLAG.basis;
      if (basisenergie) flags |= FLAG.standardenergie;
      if (/ACE SPEC/i.test(k.rarity || "")) flags |= FLAG.assSpec;
      if (/^Radiant /.test(name)) flags |= FLAG.strahlend;
      const de = k.name?.de;
      gruppeVon.set(schluessel, gruppen.length);
      gruppen.push([
        name,
        de && de !== name ? de : 0,
        typen.nr(typVon(k)),
        (k.types || []).map((t) => FARBE[t] || "").join(""),
        0,
        k.hp || 0,
        bits,
        flags,
        basisenergie ? 99 : flags & (FLAG.assSpec | FLAG.strahlend) ? 1 : 0,
      ]);
    } else {
      // Ein Nachdruck in einem neuen Set macht auch die alten Drucke wieder erlaubt
      gruppen[gruppeVon.get(schluessel)][6] |= bits;
    }

    if (!jeSet.has(code)) {
      jeSet.set(code, {
        name: s.name?.de && s.name.de !== s.name.en ? `${s.name.de} (${s.name.en ?? s.id})` : text(s.name) || s.id,
        datum: typeof s.releaseDate === "string" ? s.releaseDate : text(s.releaseDate) || "",
        groesse: s.cardCount?.official || 0,
        kuerzel: s.abbreviations?.official || s.tcgOnline || "",
        pfad: `${serie.id}/${s.id}`,
        karten: [],
      });
    }
    jeSet.get(code).karten.push([
      nr,
      gruppeVon.get(schluessel),
      k.rarity && k.rarity !== "None" ? k.rarity : "",
      `${serie.id}/${s.id}/${nr}`,
      1 | (f.foil ? 2 : 0),
      f.id,
      ...(f.foil && f.idFoil !== f.id ? [f.idFoil] : []),
    ]);
  }

  const reihenfolge = [...jeSet].sort((a, b) => b[1].datum.localeCompare(a[1].datum) || a[0].localeCompare(b[0]));
  return {
    v: 1,
    spiel: "pkm",
    bild: "https://assets.tcgdex.net/en/{x}/high.webp",
    klein: "https://assets.tcgdex.net/en/{x}/low.webp",
    sets: reihenfolge.map(([code, s]) => [code, s.name, s.datum, s.groesse, s.kuerzel]),
    typen: typen.liste,
    gruppen,
    karten: Object.fromEntries(reihenfolge.map(([code, s]) => [code, s.karten.sort((a, b) => G.nummernFolge(a[0], b[0]))])),
  };
}

function preiseFuer(katalog, cm) {
  const preise = {};
  for (const [code, karten] of Object.entries(katalog.karten)) {
    for (const [nr, , , , f, idProduct, idFoil] of karten) {
      const id = `${code}-${nr}`;
      const eintrag = cm.preise.get(idProduct);
      const grund = G.preisAus(eintrag) ?? (f & 2 ? null : G.preisAus(eintrag, "-holo"));
      if (grund) preise[id] = grund;
      if (f & 2) {
        const foil = idFoil ? G.preisAus(cm.preise.get(idFoil)) ?? G.preisAus(cm.preise.get(idFoil), "-holo") : G.preisAus(eintrag, "-holo");
        if (foil) preise[`${id}-FOIL`] = foil;
      }
    }
  }
  return preise;
}

async function lade() {
  const { daten } = await G.hole(ARCHIV, { sekunden: 300 });
  const archiv = leseArchiv(zlib.gunzipSync(daten));
  if (archiv.fehler) console.log(`  ${archiv.fehler} Dateien nicht lesbar`);
  return baueKatalog(archiv);
}

module.exports = { id: "pkm", idCardmarket: 6, verlaufAbCent: 20, FORMATE, FLAG, typVon, spielSchluessel, fassungen, leseArchiv, baueKatalog, preiseFuer, lade };
