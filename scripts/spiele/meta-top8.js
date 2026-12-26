// Magic-Ranglisten je Spielformat von MTGTop8 (mtgtop8.com).
//
// Die Seite sammelt Decks, die auf Turnieren vorn lagen, und nennt je Format den Anteil jedes
// Decktyps. Daraus wird die Rangliste: Wer oft vorn liegt, steht oben. Eine Siegquote gibt es
// dort nicht - verlorene Decks werden nicht veroeffentlicht.
//
// robots.txt erlaubt alles ausser /compare und bittet um 5 Sekunden Abstand; daran haelt sich
// dieses Modul. Decklisten aendern sich nie und werden nur einmal geholt, die Uebersicht je
// Decktyp alle paar Tage. Spielernamen werden nicht uebernommen.

const G = require("./gemeinsam");
const { stufeFuer, STUFEN_ANTEIL } = require("../meta");

const SEITE = "https://mtgtop8.com";
const ABSTAND_MS = 5000;
const TAGESMENGE = "Tagesmenge erreicht"; // gewollt, kein Ausfall

/** Reihenfolge = Reihenfolge in der App. [kommandeur]: eigene Uebersicht je Kommandeur. */
const FORMATE = [
  { id: "cEDH", name: "cEDH", kommandeur: true },
  { id: "ST", name: "Standard" },
  { id: "PI", name: "Pioneer" },
  { id: "MO", name: "Modern" },
  { id: "LE", name: "Legacy" },
  { id: "VI", name: "Vintage" },
  { id: "PAU", name: "Pauper" },
  { id: "PREM", name: "Premodern" },
  { id: "EDH", name: "Duel Commander", kommandeur: true },
];

const ZEITRAEUME = [
  { id: "2m", name: "Letzte 2 Monate", muster: /^Last 2 Months$/i },
  { id: "2w", name: "Letzte 2 Wochen", muster: /^Last 2 Weeks$/i },
  { id: "gross", name: "Große Turniere", muster: /^Last Major Events/i },
];

const TYPEN_JE_FORMAT = 14; // so viele Decktypen bekommen Decklisten
const DECKS_JE_TYP = 2;
const TAGE_FRISCH = 4; // so lange gilt die Uebersicht eines Decktyps

const flach = (html) => html.replace(/\s+/g, " ");
const ohneTags = (html) =>
  html
    .replace(/<[^>]+>/g, "")
    .replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#0?39;/g, "'").replace(/&nbsp;/g, " ")
    .trim();

/** Zeitraeume, die eine Formatseite anbietet: [{id, name}]. */
function leseZeitraeume(html) {
  const liste = new Map();
  for (const m of flach(html).matchAll(/[?&]meta=(\d+)[^>]*>(?:\s*<div[^>]*>)?\s*([^<]+?)\s*</g)) {
    if (!liste.has(m[1])) liste.set(m[1], m[2]);
  }
  return [...liste].map(([id, name]) => ({ id, name }));
}

/** Decktypen mit Anteil. Formatseiten nennen Prozent, die Kommandeur-Uebersicht Promille. */
function leseDecktypen(html) {
  const t = flach(html);
  const typen = [];
  let gruppe = null;
  const re = /<div class=meta_arch[^>]*>([A-Z]+) \d+%<\/div>|<a href=\/?archetype\?a=(\d+)[^>]*>([^<]+)<\/a>(.*?)(?=<a href=\/?archetype|<div class=meta_arch|$)/g;
  for (const m of t.matchAll(re)) {
    if (m[1]) {
      gruppe = m[1];
      continue;
    }
    const anteil = />\s*([\d.]+)\s*(%|<span[^>]*>&permil;)/.exec(m[4]);
    if (!anteil) continue;
    typen.push({ a: m[2], n: ohneTags(m[3]), w: Number(anteil[1]) / (anteil[2] === "%" ? 100 : 1000), g: gruppe });
  }
  const decks = />\s*(\d+) decks\s*</.exec(t);
  return { typen, decks: decks ? Number(decks[1]) : 0 };
}

const datumAus = (t) => {
  const m = /(\d{2})\/(\d{2})\/(\d{2})/.exec(t);
  return m ? `20${m[3]}-${m[2]}-${m[1]}` : null;
};

/** Decks eines Decktyps: [{d, e, t: Turnier, s: Sterne, p: Platz, dat}]. */
function leseDeckzeilen(html) {
  const zeilen = [];
  for (const [zeile] of flach(html).matchAll(/<tr class=hover_tr.*?<\/tr>/g)) {
    const deck = /event\?e=(\d+)&d=(\d+)/.exec(zeile);
    if (!deck) continue;
    const zellen = [...zeile.matchAll(/<td[^>]*>(.*?)<\/td>/g)].map((m) => m[1]);
    const turnier = zellen.find((z) => new RegExp(`event\\?e=${deck[1]}&f=`).test(z));
    const platz = zellen.map(ohneTags).find((z) => /^\d+(-\d+)?$/.test(z));
    zeilen.push({
      e: Number(deck[1]),
      d: Number(deck[2]),
      t: turnier ? ohneTags(turnier) : "",
      s: (zeile.match(/star\.png/g) || []).length + 3 * (zeile.match(/bigstar\.png/g) || []).length,
      p: platz || "",
      dat: datumAus(ohneTags(zellen.at(-1) || "")),
    });
  }
  return zeilen;
}

const platzZahl = (p) => Number(/(\d+)$/.exec(p)?.[1] ?? 99);

/** Die aussagekraeftigsten Decks: grosse Turniere, dann der Platz, dann das Datum. */
function besteDecks(zeilen, anzahl) {
  return [...zeilen]
    .sort((a, b) => b.s - a.s || platzZahl(a.p) - platzZahl(b.p) || String(b.dat).localeCompare(String(a.dat)) || b.d - a.d)
    .slice(0, anzahl);
}

/** "4 Ragavan, Nimble Pilferer" je Zeile, dann "Sideboard". */
function leseDeckliste(text) {
  const haupt = [];
  const seite = [];
  let ziel = haupt;
  for (const zeile of text.split(/\r?\n/)) {
    if (/^\s*sideboard/i.test(zeile)) {
      ziel = seite;
      continue;
    }
    const m = /^\s*(\d+)\s+(.+?)\s*$/.exec(zeile);
    if (m) ziel.push([Number(m[1]), m[2]]);
  }
  return { l: haupt, sb: seite };
}

/** Name wie im Katalog: "Fire/Ice" und "Fable of the Mirror-Breaker" stehen dort mit " // ". */
function namensSucher(katalog) {
  const je = new Map();
  for (const [name] of katalog.gruppen) {
    je.set(G.norm(name), name);
  }
  for (const [name] of katalog.gruppen) {
    const vorn = G.norm(name.split(" // ")[0]);
    if (!je.has(vorn)) je.set(vorn, name);
  }
  return (name) => je.get(G.norm(name)) ?? je.get(G.norm(name.split("/")[0])) ?? null;
}

/**
 * Ist [neu] dieselbe Uebersicht wie eine aus [andere]? MTGTop8 gibt fuer "Duel Commander, 2 Monate"
 * die cEDH-Uebersicht aus (Stand 2026-12-26, auch auf der Seite selbst). Zwei Formate mit gleich
 * vielen Decks und gleichen Anteilen gibt es sonst nicht.
 *
 * Verglichen wird nur mit Formaten, die in FORMATE davor stehen, siehe [davor]. Im Archiv kann
 * noch die Kopie von gestern liegen - ein Vergleich mit allen haelt dann das Original fuer die Kopie.
 */
function istKopie(neu, andere) {
  const spitze = (z) => JSON.stringify([z.decks, z.typen.slice(0, 8).map((t) => [t.a, t.w])]);
  return andere.some((z) => z && z.typen.length > 1 && spitze(z) === spitze(neu));
}

/** Dieselbe Uebersicht aller Formate, die vor [id] kommen. */
const davor = (formate, id, zeit) =>
  FORMATE.slice(0, FORMATE.findIndex((f) => f.id === id)).map((f) => formate[f.id]?.[zeit]);

/**
 * Bringt den Zwischenstand [archiv] auf den neuesten Stand und liefert die Formate fuer die App.
 * [archiv]: {decks: {d: {l, sb}}, typen: {"MO|193": {stand, decks: [...]}}, formate: {...}}
 */
async function lade(archiv, { katalog, heute, hoechstensAbrufe = 260, hole = G.hole, abstand = ABSTAND_MS }) {
  archiv.decks ??= {};
  archiv.typen ??= {};
  archiv.formate ??= {};
  const finde = namensSucher(katalog);
  let abrufe = 0;
  let zuletzt = 0;
  const seite = async (pfad) => {
    if (abrufe >= hoechstensAbrufe) throw new Error(TAGESMENGE);
    const pause = zuletzt + abstand - Date.now();
    if (pause > 0) await G.sleep(pause);
    zuletzt = Date.now();
    abrufe++;
    return (await hole(`${SEITE}/${pfad}`)).daten.toString("latin1");
  };

  // 1. Anteile je Format und Zeitraum - das Wichtigste zuerst
  for (const f of FORMATE) {
    try {
      const start = await seite(`format?f=${f.id}`);
      const angebot = leseZeitraeume(start);
      const zeiten = {};
      let kopien = 0;
      for (const z of ZEITRAEUME) {
        const treffer = angebot.find((x) => z.muster.test(x.name));
        if (!treffer) continue;
        const html = await seite(
          f.kommandeur
            ? `cEDH_decks?f=${f.id}&show=pop&cid=&meta=${treffer.id}&gamerid1=&gamerid2=&cEDH_cp=1`
            : `format?f=${f.id}&meta=${treffer.id}&a=`,
        );
        const { typen, decks } = leseDecktypen(html);
        if (!typen.length) continue;
        const neu = { meta: treffer.id, typen, decks, stand: heute };
        if (istKopie(neu, davor(archiv.formate, f.id, z.id))) {
          console.log(`  ${f.name}: ${z.name} zeigt die Daten eines anderen Formats - weggelassen`);
          kopien++;
          continue;
        }
        zeiten[z.id] = neu;
      }
      if (Object.keys(zeiten).length) archiv.formate[f.id] = zeiten;
      // Nur Kopien bekommen: Dann war auch der alte Stand eine
      else if (kopien) delete archiv.formate[f.id];
      console.log(`  ${f.name}: ${Object.entries(zeiten).map(([k, z]) => `${k} ${z.typen.length} Typen/${z.decks} Decks`).join(", ")}`);
    } catch (e) {
      G.ausfall(`MTGTop8 ${f.name}: ${e.message} - bisheriger Stand bleibt`);
    }
  }

  // 2. Beispieldecks: reihum je Format der naechste Decktyp, damit bei knapper Menge alle etwas haben
  const offen = [];
  for (let i = 0; i < TYPEN_JE_FORMAT; i++) {
    for (const f of FORMATE) {
      const z = archiv.formate[f.id]?.["2m"] ?? archiv.formate[f.id]?.["2w"];
      const typ = z?.typen[i];
      if (typ) offen.push({ f, typ, meta: z.meta });
    }
  }
  const tag = (d) => Date.parse(d) / 86400_000;
  try {
    for (const { f, typ, meta } of offen) {
      const schluessel = `${f.id}|${typ.a}`;
      const alt = archiv.typen[schluessel];
      if (!alt || tag(heute) - tag(alt.stand) >= TAGE_FRISCH) {
        const html = await seite(`archetype?a=${typ.a}&meta=${meta}&f=${f.id}`);
        const beste = besteDecks(leseDeckzeilen(html), DECKS_JE_TYP);
        if (beste.length) archiv.typen[schluessel] = { stand: heute, decks: beste };
      }
      for (const d of archiv.typen[schluessel]?.decks ?? []) {
        if (archiv.decks[d.d]) continue;
        const { l, sb } = leseDeckliste(await seite(`mtgo?d=${d.d}`));
        if (l.length) archiv.decks[d.d] = { l, sb };
      }
    }
  } catch (e) {
    if (e.message === TAGESMENGE) console.log(`  Decklisten: ${e.message} - Rest beim naechsten Lauf`);
    else G.ausfall(`MTGTop8 Decklisten: ${e.message} - Rest beim naechsten Lauf`);
  }

  // Aufraeumen: Decks, auf die kein Decktyp mehr zeigt, und Decktypen, die lange fehlen
  for (const [k, t] of Object.entries(archiv.typen)) if (tag(heute) - tag(t.stand) > 60) delete archiv.typen[k];
  const gebraucht = new Set(Object.values(archiv.typen).flatMap((t) => t.decks.map((d) => String(d.d))));
  for (const d of Object.keys(archiv.decks)) if (!gebraucht.has(d)) delete archiv.decks[d];
  console.log(`  MTGTop8: ${abrufe} Abrufe, ${Object.keys(archiv.decks).length} Decklisten`);

  return fuerApp(archiv, finde);
}

/** Aus dem Archiv die Formate und Decks fuer meta.json. */
function fuerApp(archiv, finde) {
  const formate = [];
  const decks = {};
  const uebersetze = (liste) => liste.map(([zahl, name]) => [zahl, finde(name) ?? name]);
  for (const f of FORMATE) {
    for (const z of ZEITRAEUME) {
      const s = archiv.formate[f.id]?.[z.id];
      if (!s) continue;
      formate.push({
        id: f.id,
        name: f.name,
        quelle: "top8",
        art: "anteil",
        zeit: z.id,
        zeitName: z.name,
        bis: s.stand,
        zahl: s.decks,
        kommandeur: !!f.kommandeur,
        url: `${SEITE}/format?f=${f.id}`,
        liste: [...s.typen]
          .sort((a, b) => b.w - a.w || a.n.localeCompare(b.n))
          .slice(0, 60)
          .map((t) => ({
            r: `${f.id}|${t.a}`,
            n: t.n,
            st: stufeFuer(t.w, STUFEN_ANTEIL),
            a: Number(t.w.toFixed(4)),
            ...(t.g ? { g: t.g } : {}),
            u: `${SEITE}/archetype?a=${t.a}&meta=${s.meta}&f=${f.id}`,
          })),
      });
    }
  }
  for (const [schluessel, t] of Object.entries(archiv.typen)) {
    const f = FORMATE.find((x) => x.id === schluessel.split("|")[0]);
    const liste = t.decks
      .filter((d) => archiv.decks[d.d])
      .map((d) => {
        const roh = archiv.decks[d.d];
        // Bei Commander steht der Kommandeur im "Sideboard" der Textliste
        const haupt = uebersetze(roh.l);
        const seite = uebersetze(roh.sb);
        return {
          t: d.t,
          p: d.p,
          d: d.dat,
          u: `${SEITE}/event?e=${d.e}&d=${d.d}&f=${schluessel.split("|")[0]}`,
          l: haupt,
          ...(f?.kommandeur ? { k: seite.map(([, n]) => n) } : { sb: seite }),
        };
      });
    if (liste.length) decks[schluessel] = liste;
  }
  return { formate, decks };
}

module.exports = { FORMATE, istKopie, davor, leseZeitraeume, leseDecktypen, leseDeckzeilen, besteDecks, leseDeckliste, namensSucher, fuerApp, lade };
