// Datenlauf fuer Magic, Pokemon, Lorcana, Dragon Ball Fusion World und Final Fantasy.
//
//   node scripts/spiele/lauf.js --ziel <ordner> [--vorher <ordner>] [--spiele mtg,pkm] [--ohne-meta]
//
// <vorher> ist der zuletzt veroeffentlichte Stand (Branch "daten"). Er liefert den Preisverlauf,
// die Archive der Ranglisten - und ersetzt alles, was heute nicht zu holen war: Faellt eine
// Quelle aus, bleibt ihr alter Stand stehen, und die anderen Spiele laufen normal weiter.
//
// Ergebnis in <ziel>/index.json: je Datei Groesse und Pruefsumme. Die App laedt nur, was sich
// geaendert hat.

const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const G = require("./gemeinsam");

const SPIELE = {
  mtg: require("./magic"),
  pkm: require("./pokemon"),
  lor: require("./lorcana"),
  fw: require("./fusionworld"),
  ff: require("./finalfantasy"),
};

/** Mindestzahl an Karten. Darunter ist eine Quelle kaputt, und der alte Katalog bleibt. */
const MINDESTENS = { mtg: 90_000, pkm: 18_000, lor: 3_000, fw: 3_500, ff: 5_000 };

const QUELLEN = {
  playgroup: { id: "playgroup", name: "Playgroup.gg", url: "https://playgroup.gg/commanders", lizenz: "CC BY 4.0" },
  top8: { id: "top8", name: "MTGTop8", url: "https://mtgtop8.com" },
  limitless: { id: "limitless", name: "Limitless", url: "https://play.limitlesstcg.com" },
};

function argumente(liste) {
  const a = { spiele: Object.keys(SPIELE), meta: true };
  for (let i = 0; i < liste.length; i++) {
    if (liste[i] === "--ziel") a.ziel = liste[++i];
    else if (liste[i] === "--vorher") a.vorher = liste[++i];
    else if (liste[i] === "--spiele") a.spiele = liste[++i].split(",");
    else if (liste[i] === "--ohne-meta") a.meta = false;
    else if (liste[i] === "--abrufe") a.abrufe = Number(liste[++i]);
    else throw new Error(`Unbekannt: ${liste[i]}`);
  }
  if (!a.ziel) throw new Error("--ziel fehlt");
  return a;
}

const anzahlKarten = (k) => Object.values(k?.karten || {}).reduce((s, l) => s + l.length, 0);

/** Produktnummern der Haupt-Ausgabe je Set, fuer die Suche auf Cardmarket. */
function mitAusgaben(katalog, cm) {
  const ausgabe = new Map(cm.produkte.map((p) => [p.idProduct, p.idExpansion]));
  for (const s of katalog.sets) {
    const je = new Map();
    for (const k of katalog.karten[s[0]]) {
      const id = ausgabe.get(k[5]);
      if (id) je.set(id, (je.get(id) || 0) + 1);
    }
    const [beste] = [...je].sort((a, b) => b[1] - a[1]);
    while (s.length < 5) s.push("");
    s[5] = beste ? beste[0] : 0;
  }
  return katalog;
}

/**
 * Deutsche Namen kommen aus einer eigenen Datei. War die heute nicht zu holen, gelten die
 * bisherigen weiter - sonst faende die App bis zum naechsten Lauf keine deutsche Karte.
 */
function mitAltenNamen(katalog, vorher) {
  const alt = new Map((vorher?.gruppen || []).filter((g) => g[1]).map((g) => [g[0], g[1]]));
  for (const g of katalog.gruppen) if (!g[1] && alt.has(g[0])) g[1] = alt.get(g[0]);
  return katalog;
}

async function karten(id, spiel, ordner, alt) {
  const cm = await G.ladeCardmarket(spiel.idCardmarket);
  const vorher = G.leseGz(path.join(alt, "katalog.json.gz"));
  let katalog, preise, versionen;
  const pruefe = (k) => {
    const n = anzahlKarten(k);
    if (n < MINDESTENS[id]) throw new Error(`nur ${n} Karten`);
    return k;
  };
  try {
    if (id === "fw") {
      ({ katalog, preise, versionen } = await spiel.lade(cm, vorher));
      pruefe(katalog);
    } else {
      katalog = mitAltenNamen(pruefe(await spiel.lade(cm, vorher)), vorher);
    }
    mitAusgaben(katalog, cm);
  } catch (e) {
    if (!vorher) throw e;
    G.ausfall(`Katalog: ${e.message} - bisheriger Stand bleibt`);
    katalog = vorher;
    preise = versionen = undefined;
  }
  if (id === "fw" && !preise) {
    // Ohne frische Zuordnung: neue Preise fuer die bekannten Produktnummern
    preise = {};
    for (const [s, l] of Object.entries(katalog.karten)) {
      for (const k of l) {
        const p = G.preisAus(cm.preise.get(k[5]));
        if (p) preise[`${s}-${k[0]}`] = p;
      }
    }
    versionen = G.leseGz(path.join(alt, "versionen.json.gz"));
  }
  preise ??= spiel.preiseFuer(katalog, cm);
  if (Object.keys(preise).length < anzahlKarten(katalog) * 0.3) throw new Error("zu wenige Preise");

  G.schreibeGz(path.join(ordner, "katalog.json.gz"), katalog);
  G.schreibeGz(path.join(ordner, "preise.json.gz"), { asOf: cm.asOf, prices: preise });
  if (versionen) G.schreibeGz(path.join(ordner, "versionen.json.gz"), versionen);
  const v = G.schreibeVerlauf(path.join(ordner, "verlauf"), path.join(alt, "verlauf"), cm.asOf, preise, spiel.verlaufAbCent);
  console.log(`  ${anzahlKarten(katalog)} Karten, ${Object.keys(preise).length} Preise vom ${cm.asOf}, Verlauf ${v.sets} Sets/${v.reihen} Reihen/${Math.round(v.bytes / 1024)} KB`);
  return katalog;
}

async function meta(id, katalog, ordner, alt, heute, abrufe) {
  const archiv = G.leseGz(path.join(alt, "archiv.json.gz"), {});
  let formate = [];
  let decks = {};
  if (id === "mtg") {
    archiv.playgroup ??= {};
    archiv.top8 ??= {};
    const [commander, top8] = await Promise.all([
      require("./meta-playgroup").lade(archiv.playgroup, { heute }),
      require("./meta-top8").lade(archiv.top8, { katalog, heute, ...(abrufe ? { hoechstensAbrufe: abrufe } : {}) }),
    ]);
    formate = [...commander, ...top8.formate];
    decks = top8.decks;
  } else if (id === "pkm" || id === "lor") {
    archiv.limitless ??= {};
    ({ formate, decks } = await require("./meta-limitless").lade(archiv.limitless, { spiel: id, katalog, heute }));
  }
  G.schreibeGz(path.join(ordner, "archiv.json.gz"), archiv); // nur fuer den naechsten Lauf
  const benutzt = new Set(formate.map((f) => f.quelle));
  G.schreibeGz(path.join(ordner, "meta.json.gz"), {
    stand: heute,
    quellen: Object.values(QUELLEN).filter((q) => benutzt.has(q.id)),
    formate,
    decks,
  });
  console.log(`  Ranglisten: ${formate.map((f) => `${f.name}/${f.zeit} ${f.liste.length}`).join(", ") || "keine"}`);
}

async function precons(katalog, ordner, alt, heute) {
  const datei = "precons-archiv.json.gz";
  const { archiv, decks } = await require("./precons").lade(G.leseGz(path.join(alt, datei)), { katalog });
  G.schreibeGz(path.join(ordner, datei), archiv);
  G.schreibeGz(path.join(ordner, "precons.json.gz"), { stand: heute, decks });
}

/** Kopiert, was der heutige Lauf nicht neu geschrieben hat. */
function ergaenze(ordner, alt) {
  if (!fs.existsSync(alt)) return;
  for (const f of fs.readdirSync(alt)) {
    const ziel = path.join(ordner, f);
    if (!fs.existsSync(ziel)) fs.cpSync(path.join(alt, f), ziel, { recursive: true });
  }
}

/** Verzeichnis fuer die App: Groesse und Pruefsumme je Datei. */
function verzeichnis(ziel) {
  const spiele = {};
  for (const id of Object.keys(SPIELE)) {
    const ordner = path.join(ziel, id);
    if (!fs.existsSync(path.join(ordner, "katalog.json.gz"))) continue;
    const dateien = {};
    for (const f of ["katalog", "preise", "versionen", "meta", "precons"]) {
      const datei = path.join(ordner, `${f}.json.gz`);
      if (!fs.existsSync(datei)) continue;
      const b = fs.readFileSync(datei);
      dateien[f] = { groesse: b.length, sha: crypto.createHash("sha256").update(b).digest("hex").slice(0, 16) };
    }
    const verlauf = path.join(ordner, "verlauf");
    spiele[id] = {
      preiseVom: G.leseGz(path.join(ordner, "preise.json.gz"))?.asOf ?? null,
      dateien,
      verlauf: fs.existsSync(verlauf) ? fs.readdirSync(verlauf).map(G.setDerDatei).filter(Boolean).sort() : [],
    };
  }
  return { v: 1, stand: new Date().toISOString(), spiele };
}

async function main() {
  const a = argumente(process.argv.slice(2));
  const heute = new Date().toISOString().slice(0, 10);
  let fehler = 0;
  // Nacheinander: Magic braucht allein schon ueber ein Gigabyte Speicher
  for (const id of a.spiele) {
    const spiel = SPIELE[id];
    if (!spiel) throw new Error(`Unbekanntes Spiel ${id}`);
    const ordner = path.join(a.ziel, id);
    const alt = a.vorher ? path.join(a.vorher, id) : path.join(a.ziel, "__keiner__");
    console.log(`\n${id}`);
    fs.mkdirSync(ordner, { recursive: true });
    let katalog;
    try {
      katalog = await karten(id, spiel, ordner, alt);
    } catch (e) {
      fehler++;
      console.log(`  FEHLER Karten: ${e.message}`);
    }
    if (katalog && a.meta) {
      const teile = [["Ranglisten", () => meta(id, katalog, ordner, alt, heute, a.abrufe)]];
      if (id === "mtg") teile.push(["Precons", () => precons(katalog, ordner, alt, heute)]);
      for (const [name, tu] of teile) {
        try {
          await tu();
        } catch (e) {
          fehler++;
          console.log(`  FEHLER ${name}: ${e.message}`);
        }
      }
    }
    ergaenze(ordner, alt);
  }
  // Spiele, die heute nicht dran waren
  if (a.vorher) for (const id of Object.keys(SPIELE)) ergaenze(path.join(a.ziel, id), path.join(a.vorher, id));
  const index = verzeichnis(a.ziel);
  fs.writeFileSync(path.join(a.ziel, "index.json"), JSON.stringify(index), "utf8");
  for (const [id, s] of Object.entries(index.spiele)) {
    console.log(`${id}: ${Object.entries(s.dateien).map(([f, d]) => `${f} ${Math.round(d.groesse / 1024)} KB`).join(", ")}`);
  }
  // Ein Ausfall soll sichtbar sein, das Veroeffentlichen aber nicht verhindern (siehe Workflow)
  if (G.ausfaelle.length) console.log(`\nAusgefallen:\n  ${G.ausfaelle.join("\n  ")}`);
  if (fehler || G.ausfaelle.length) process.exitCode = 2;
  if (!Object.keys(index.spiele).length) process.exitCode = 1;
}

module.exports = { argumente, mitAusgaben, mitAltenNamen, meta, ergaenze, verzeichnis };

if (require.main === module) {
  main().catch((e) => {
    console.error(e);
    process.exit(1);
  });
}
