// Ranglisten der Leader ("Tierlist") aus Turnierergebnissen - reine Rechnung, ohne Netz.
//
// Zwei Quellen, zwei Rechenwege:
//
//   Limitless (Online-Turniere): Jede Partie ist bekannt, auch die verlorenen. Daraus folgt
//   eine echte Siegquote. Sie wird zur Mitte gezogen, solange es wenige Partien sind - sonst
//   stuende ein Leader mit 3 Siegen aus 3 Partien ueber einem mit 300 Siegen aus 500.
//
//   onepiecetopdecks (Turniere vor Ort): Veroeffentlicht werden nur gute Platzierungen, nie
//   die Verlierer. Eine Siegquote waere hier erfunden; gezaehlt werden Punkte je Platz.
//
// Benutzt von fetch-meta.js und fetch-decks.js, geprueft in meta.test.js.

const LEADER_RE = /^(?:(?:OP|EB|ST|PRB)\d{2}|P)-\d{3}$/;

/** So viele gedachte ausgeglichene Partien zaehlen bei der Siegquote mit. */
const GLAETTUNG = 60;

/** Unter so vielen gewerteten Partien bekommt ein Leader keinen Rang. */
const MIN_PARTIEN = 30;

/** Untergrenzen der Stufen nach geglaetteter Siegquote. Darunter: D. */
const STUFEN_QUOTE = [["S", 0.54], ["A", 0.515], ["B", 0.49], ["C", 0.465]];

/** Untergrenzen der Stufen nach Anteil an allen Platzierungspunkten. Darunter: D. */
const STUFEN_ANTEIL = [["S", 0.1], ["A", 0.05], ["B", 0.025], ["C", 0.01]];

/** Punkte je Endplatz. Knapp dahinter liegende Plaetze zaehlen deutlich weniger als der Sieg. */
const PLATZ_PUNKTE = [[1, 10], [2, 7], [4, 5], [8, 3], [16, 2]];

function stufeFuer(wert, stufen) {
  for (const [name, ab] of stufen) if (wert >= ab) return name;
  return "D";
}

const runde = (x, stellen = 4) => Number(x.toFixed(stellen));

/**
 * Set-Kuerzel aus einem Turniernamen oder Seitennamen: "[OP18] ChinoizeCup #151" -> OP18.
 *
 * Stehen EB und OP direkt zusammen ("eb05op18", "EB05+OP18"), zaehlt das OP-Set: Es kam
 * zuletzt dazu und bestimmt das Format.
 */
function setAusName(text) {
  const doppelt = doppelSet(text);
  if (doppelt) return doppelt.neu;
  const m = /(?<![A-Z])(OP|EB|PRB)[-_ ]?(\d{1,2})(?!\d)/i.exec(text ?? "");
  return m ? `${m[1].toUpperCase()}${m[2].padStart(2, "0")}` : null;
}

/** "eb05op18" -> {alt: "EB05", neu: "OP18"}, sonst null. */
function doppelSet(text) {
  const m = /(?<![A-Z])EB[-_ ]?(\d{1,2})[-_ +/&]{0,3}OP[-_ ]?(\d{1,2})(?!\d)/i.exec(text ?? "");
  return m ? { alt: `EB${m[1].padStart(2, "0")}`, neu: `OP${m[2].padStart(2, "0")}` } : null;
}

/** "10/4/2026" -> "2026-10-04". Unlesbar: null. */
function tagAus(roh) {
  const m = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(String(roh ?? "").trim());
  return m ? `${m[3]}-${m[1].padStart(2, "0")}-${m[2].padStart(2, "0")}` : null;
}

/**
 * Teilt eine Seite, die zwei Sets zusammenfasst ("eb05op18"), in beide Formate auf.
 *
 * Neues Format ab dem ersten Tag, an dem Karten des neuen Sets gespielt wurden. Damit ein
 * Tippfehler im Datum die Grenze nicht verschiebt, muss binnen einer Woche ein zweites
 * solches Deck folgen. Ein Deck mit Karten des neuen Sets gehoert immer ins neue Format.
 */
function teileSets(decks, { alt, neu }) {
  const hatNeue = (d) => d.cards.some((c) => c.id.startsWith(`${neu}-`));
  const tage = decks.filter(hatNeue).map((d) => tagAus(d.date)).filter(Boolean).sort();
  const abstand = (a, b) => (Date.parse(b) - Date.parse(a)) / 86400_000;
  const grenze = tage.find((t, i) => i + 1 < tage.length && abstand(t, tage[i + 1]) <= 7) ?? tage[0];
  return decks.map((d) => {
    const tag = tagAus(d.date);
    const neues = hatNeue(d) || (grenze !== undefined && (tag === null || tag >= grenze));
    return { ...d, set: neues ? neu : alt };
  });
}

// ---------------------------------------------------------------------------- Limitless

/**
 * Ein Turnier auf das Noetige verdichtet - so wird es archiviert.
 *
 * Partien zaehlen nur mit zwei Spielern (kein Freilos), mit Ergebnis und zwischen zwei
 * verschiedenen Leadern: Das Spiegelduell steht immer 1:1 und zoege jede Quote zur Mitte,
 * am staerksten beim meistgespielten Deck. Namen von Spielern werden nicht gespeichert.
 */
// [deckRe]: wie eine Deck-ID aussieht - bei One Piece die Nummer des Leaders, bei anderen
// Spielen (scripts/spiele/meta-limitless.js) der Decktyp.
function verdichteTurnier(turnier, ergebnis, partien, deckRe = LEADER_RE) {
  const leaderVon = new Map();
  const leader = {};
  let ohneLeader = 0;
  for (const s of ergebnis) {
    const id = s.deck?.id;
    if (!deckRe.test(id ?? "")) {
      ohneLeader++;
      continue;
    }
    leaderVon.set(s.player, id);
    const e = (leader[id] ??= [0, 0, 0]); // Spieler, bester Platz, Plaetze unter den ersten 8
    e[0]++;
    const platz = Number.isInteger(s.placing) ? s.placing : 0;
    if (platz > 0) {
      if (e[1] === 0 || platz < e[1]) e[1] = platz;
      if (platz <= 8) e[2]++;
    }
  }

  const duelle = {};
  for (const p of partien ?? []) {
    const a = leaderVon.get(p.player1), b = leaderVon.get(p.player2);
    if (!a || !b || a === b) continue;
    const sieger = p.winner === p.player1 ? a : p.winner === p.player2 ? b : null;
    if (!sieger) continue; // unentschieden, doppelt verloren oder ohne Ergebnis
    const [x, y] = a < b ? [a, b] : [b, a];
    const d = (duelle[`${x}|${y}`] ??= [0, 0]);
    d[sieger === x ? 0 : 1]++;
  }

  const spitze = ergebnis
    .filter((s) => leaderVon.has(s.player) && s.placing >= 1 && s.placing <= 8)
    .sort((a, b) => a.placing - b.placing)
    .map((s) => [s.placing, leaderVon.get(s.player), s.record?.wins ?? 0, s.record?.losses ?? 0]);

  return {
    n: turnier.name,
    d: String(turnier.date).slice(0, 10),
    s: setAusName(turnier.name),
    z: ergebnis.length,
    ...(ohneLeader ? { o: ohneLeader } : {}),
    l: leader,
    t: spitze,
    p: duelle,
  };
}

/** Rangliste eines Sets nach geglaetteter Siegquote. [turniere] sind Archiv-Eintraege mit id. */
function ranglisteNachSiegquote(turniere) {
  const je = new Map();
  const von = (id) => {
    if (!je.has(id)) je.set(id, { spieler: 0, siege: 0, niederlagen: 0, erste: 0, top8: 0, duelle: new Map() });
    return je.get(id);
  };
  let spieler = 0;
  for (const t of turniere) {
    for (const [id, [anzahl, bester, top8]] of Object.entries(t.l)) {
      const e = von(id);
      e.spieler += anzahl;
      e.top8 += top8;
      if (bester === 1) e.erste++;
      spieler += anzahl;
    }
    for (const [paar, [siegeX, siegeY]] of Object.entries(t.p)) {
      const [x, y] = paar.split("|");
      for (const [ich, gegner, s, n] of [[x, y, siegeX, siegeY], [y, x, siegeY, siegeX]]) {
        const e = von(ich);
        e.siege += s;
        e.niederlagen += n;
        const d = e.duelle.get(gegner) ?? [0, 0];
        e.duelle.set(gegner, [d[0] + s, d[1] + n]);
      }
    }
  }

  const zeilen = [...je].map(([id, e]) => {
    const partien = e.siege + e.niederlagen;
    const wert = (e.siege + GLAETTUNG / 2) / (partien + GLAETTUNG);
    const gewertet = partien >= MIN_PARTIEN;
    return {
      l: id,
      n: e.spieler,
      a: runde(spieler === 0 ? 0 : e.spieler / spieler),
      s: e.siege,
      v: e.niederlagen,
      e: e.erste,
      t: e.top8,
      w: runde(wert),
      st: gewertet ? stufeFuer(wert, STUFEN_QUOTE) : null,
      // Bilanz gegen die haeufigsten Gegner, haeufigster zuerst
      g: [...e.duelle]
        .map(([gegner, [s, n]]) => [gegner, s, n])
        .filter(([, s, n]) => s + n >= 5)
        .sort((x, y) => y[1] + y[2] - x[1] - x[2] || x[0].localeCompare(y[0]))
        .slice(0, 12),
    };
  });
  // Ohne Rang ans Ende: Dort entscheidet, wie oft der Leader gespielt wurde
  zeilen.sort((a, b) => {
    if ((a.st === null) !== (b.st === null)) return a.st === null ? 1 : -1;
    if (a.st === null) return b.n - a.n || a.l.localeCompare(b.l);
    return b.w - a.w || b.n - a.n || a.l.localeCompare(b.l);
  });
  return zeilen;
}

/** Fasst die archivierten Turniere je Set zusammen, neuestes Set zuerst. */
function limitlessSets(archiv, { hoechstens = 3, minTurniere = 3 } = {}) {
  const jeSet = new Map();
  for (const [id, t] of Object.entries(archiv)) {
    if (!t.s) continue;
    if (!jeSet.has(t.s)) jeSet.set(t.s, []);
    jeSet.get(t.s).push({ id, ...t });
  }
  return [...jeSet]
    .filter(([, turniere]) => turniere.length >= minTurniere)
    .map(([set, turniere]) => {
      turniere.sort((a, b) => b.d.localeCompare(a.d) || a.id.localeCompare(b.id));
      return {
        set,
        von: turniere.at(-1).d,
        bis: turniere[0].d,
        turniere: turniere.length,
        spieler: turniere.reduce((s, t) => s + t.z, 0),
        leader: ranglisteNachSiegquote(turniere),
        liste: turniere.map((t) => ({ id: t.id, n: t.n, d: t.d, z: t.z, t: t.t })),
      };
    })
    .sort((a, b) => b.bis.localeCompare(a.bis) || b.von.localeCompare(a.von))
    .slice(0, hoechstens);
}

// --------------------------------------------------------------------- onepiecetopdecks

/**
 * Liest die Platzierung: "1st (5-0)" -> 1, "T8 (6-1)" -> 8, "2nd Place" -> 2.
 * Ohne lesbaren Platz ("NA (9-2)") null - das Deck war gut genug zum Veroeffentlichen,
 * aber auf welchem Platz, ist unbekannt.
 */
function platzAus(text) {
  const t = String(text ?? "").trim();
  const m = /^(?:T(?:op)?\s*(\d{1,4})|(\d{1,4})\s*(?:st|nd|rd|th)?)(?![\d-])/i.exec(t);
  const zahl = m ? Number(m[1] ?? m[2]) : NaN;
  return zahl >= 1 ? zahl : null;
}

function punkteFuer(platz) {
  if (platz === null) return 1;
  for (const [bis, punkte] of PLATZ_PUNKTE) if (platz <= bis) return punkte;
  return 1;
}

/**
 * Gewicht eines Turniers: 3 ab 500 Spielern, 2 ab 100, sonst 1.
 *
 * Die Spielerzahl steht oft beim Veranstalter: "PPG(1000 )". Fehlt sie, zaehlen Regionals,
 * Treasure Cups und Meisterschaften als gross - ausser sie laufen im Laden ("Store TC").
 */
function gewicht(turnier, veranstalter) {
  const m = /\(\s*(\d{1,4})\s*\)/.exec(`${veranstalter ?? ""} ${turnier ?? ""}`);
  if (m) {
    const n = Number(m[1]);
    return n >= 500 ? 3 : n >= 100 ? 2 : 1;
  }
  const t = String(turnier ?? "");
  if (/^\s*(store|shop)/i.test(t)) return 1;
  return /\b(regionals?|treasure|TC|nationals?|area ?qualifiers?|championships?|finals?|worlds?)\b/i.test(t) ? 3 : 1;
}

/** Punkte eines Decks: Platz mal Gewicht des Turniers. */
const deckPunkte = (d) => punkteFuer(platzAus(d.placement)) * gewicht(d.tournament, d.host);

/** Rangliste nach Platzierungspunkten. [decks]: {leaderId, placement, tournament, host}. */
function ranglisteNachPlatzierung(decks) {
  const je = new Map();
  let punkte = 0, anzahl = 0;
  for (const d of decks) {
    if (!LEADER_RE.test(d.leaderId ?? "")) continue;
    const platz = platzAus(d.placement);
    const p = deckPunkte(d);
    if (!je.has(d.leaderId)) je.set(d.leaderId, { n: 0, p: 0, erste: 0, top8: 0 });
    const e = je.get(d.leaderId);
    e.n++;
    e.p += p;
    if (platz === 1) e.erste++;
    if (platz !== null && platz <= 8) e.top8++;
    punkte += p;
    anzahl++;
  }
  return [...je]
    .map(([id, e]) => {
      const wert = punkte === 0 ? 0 : e.p / punkte;
      return {
        l: id,
        n: e.n,
        a: runde(anzahl === 0 ? 0 : e.n / anzahl),
        p: e.p,
        e: e.erste,
        t: e.top8,
        w: runde(wert),
        st: stufeFuer(wert, STUFEN_ANTEIL),
      };
    })
    .sort((a, b) => b.p - a.p || b.e - a.e || b.n - a.n || a.l.localeCompare(b.l));
}

module.exports = {
  stufeFuer,
  LEADER_RE,
  GLAETTUNG,
  MIN_PARTIEN,
  STUFEN_QUOTE,
  STUFEN_ANTEIL,
  setAusName,
  doppelSet,
  tagAus,
  teileSets,
  gewicht,
  verdichteTurnier,
  ranglisteNachSiegquote,
  limitlessSets,
  platzAus,
  punkteFuer,
  deckPunkte,
  ranglisteNachPlatzierung,
};
