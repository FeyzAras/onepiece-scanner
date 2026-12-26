// Holt Turnierergebnisse von der oeffentlichen Limitless-API und rechnet daraus die Rangliste
// der Leader. Schreibt
//   docs/data/limitless-archiv.json  jedes Turnier einmal, verdichtet (nur fuer dieses Skript)
//   docs/data/meta.json              Ranglisten und Turniere je Set (laedt die App)
//
// Ausfuehren: node scripts/fetch-meta.js
//
// Zur Quelle: https://docs.limitlesstcg.com/developer.html - die Schnittstelle ist dafuer
// gedacht und braucht fuer Turnierdaten keinen Schluessel. Erlaubt sind 50 Anfragen in
// 5 Minuten; das Skript liest die Kopfzeile "RateLimit" und wartet, wenn es knapp wird.
// Beendete Turniere aendern sich nicht mehr, deshalb das Archiv: Taeglich kommen nur die
// neuen dazu.

const fs = require("fs");
const path = require("path");
const M = require("./meta");

const API = "https://play.limitlesstcg.com/api";
const ORDNER = path.join(__dirname, "..", "docs", "data");
const ARCHIV = path.join(ORDNER, "limitless-archiv.json");
const OUT = path.join(ORDNER, "meta.json");

const MIN_SPIELER = 16; // darunter sagt ein Turnier nichts ueber das Feld aus
const RUHE_STUNDEN = 8; // so lange nach dem Start gilt ein Turnier als beendet
const TAGE = 150; // aelteres holt das Skript nicht mehr nach
const SETS = 3; // so viele Sets kommen in die App-Datei

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Restliche Anfragen und Sekunden bis zum naechsten Fenster: `"50-in-5min"; r=49; t=300`. */
function leseLimit(kopf) {
  const r = /r=(\d+)/.exec(kopf ?? ""), t = /t=(\d+)/.exec(kopf ?? "");
  return r && t ? { rest: Number(r[1]), sekunden: Number(t[1]) } : null;
}

async function hole(pfad) {
  for (let versuch = 0; ; versuch++) {
    const res = await fetch(`${API}${pfad}`, { signal: AbortSignal.timeout(60_000) });
    const limit = leseLimit(res.headers.get("ratelimit"));
    if (res.status === 429 && versuch < 2) {
      const warten = Number(res.headers.get("retry-after")) || limit?.sekunden || 300;
      console.log(`  Abruflimit erreicht - ${warten} s Pause`);
      await sleep((warten + 1) * 1000);
      continue;
    }
    if (!res.ok) throw new Error(`HTTP ${res.status} bei ${pfad}`);
    const daten = await res.json();
    if (limit && limit.rest <= 1) {
      console.log(`  Abruflimit fast erreicht - ${limit.sekunden} s Pause`);
      await sleep((limit.sekunden + 1) * 1000);
    } else {
      await sleep(400);
    }
    return daten;
  }
}

function leseJson(datei, sonst) {
  try {
    return JSON.parse(fs.readFileSync(datei, "utf8"));
  } catch {
    return sonst;
  }
}

/** Welche Turniere noch geholt werden: One Piece mit Set im Namen, gross genug, beendet. */
function auswahl(liste, archiv, jetzt = Date.now()) {
  return liste.filter((t) => {
    const start = Date.parse(t.date);
    return (
      t.game === "OP" &&
      t.players >= MIN_SPIELER &&
      M.setAusName(t.name) !== null &&
      !(t.id in archiv) &&
      start < jetzt - RUHE_STUNDEN * 3600_000 &&
      start > jetzt - TAGE * 86400_000
    );
  });
}

function schreibe(datei, inhalt) {
  fs.mkdirSync(path.dirname(datei), { recursive: true });
  fs.writeFileSync(datei, inhalt, "utf8");
}

async function main() {
  const gespeichert = leseJson(ARCHIV, {});
  const archiv = gespeichert.turniere ?? {};
  // Leader-Namen aus der Quelle: Die App kennt neue Leader erst mit dem naechsten App-Update
  const namen = gespeichert.namen ?? {};
  const vorher = Object.keys(archiv).length;

  const liste = await hole("/tournaments?game=OP&limit=500");
  if (!Array.isArray(liste)) throw new Error("Unerwartete Antwort der Turnierliste");
  const neu = auswahl(liste, archiv);
  console.log(`Limitless: ${liste.length} Turniere gelistet, ${vorher} im Archiv, ${neu.length} neu`);

  let fehler = 0;
  for (const t of neu) {
    try {
      const ergebnis = await hole(`/tournaments/${t.id}/standings`);
      const partien = await hole(`/tournaments/${t.id}/pairings`);
      const eintrag = M.verdichteTurnier(t, ergebnis, partien);
      const mitLeader = Object.values(eintrag.l).reduce((s, e) => s + e[0], 0);
      // Ohne Leader oder ohne Ergebnis: trotzdem merken, damit es nicht taeglich neu geholt wird
      if (mitLeader < eintrag.z / 2 || eintrag.t.length === 0) {
        archiv[t.id] = { n: eintrag.n, d: eintrag.d, s: null, z: eintrag.z, l: {}, t: [], p: {} };
        console.log(`  ${eintrag.d} ${eintrag.n}: uebergangen (${mitLeader} von ${eintrag.z} mit Leader)`);
        continue;
      }
      archiv[t.id] = eintrag;
      for (const s of ergebnis) {
        if (s.deck?.name && M.LEADER_RE.test(s.deck.id ?? "")) namen[s.deck.id] = s.deck.name;
      }
      console.log(`  ${eintrag.d} ${eintrag.s} ${eintrag.n}: ${eintrag.z} Spieler, ${partien.length} Partien`);
    } catch (e) {
      fehler++;
      console.log(`  ${t.name}: FEHLER ${String(e.message).slice(0, 80)}`);
      if (fehler >= 3) {
        console.log("  Drei Fehler - Rest beim naechsten Lauf.");
        break;
      }
    }
  }

  const sets = M.limitlessSets(archiv, { hoechstens: SETS });
  if (sets.length === 0) {
    console.error("Keine auswertbaren Turniere - meta.json bleibt unveraendert.");
    process.exit(1);
  }

  // Eine Zeile je Turnier: So zeigt git bei neuen Turnieren nur die neuen Zeilen
  const zeilen = Object.keys(archiv)
    .sort((a, b) => archiv[a].d.localeCompare(archiv[b].d) || a.localeCompare(b))
    .map((id) => `${JSON.stringify(id)}:${JSON.stringify(archiv[id])}`);
  const alleNamen = Object.fromEntries(Object.entries(namen).sort(([a], [b]) => a.localeCompare(b)));
  schreibe(ARCHIV, `{"namen":${JSON.stringify(alleNamen)},\n"turniere":{\n${zeilen.join(",\n")}\n}}\n`);
  const gezeigt = new Set(sets.flatMap((s) => s.leader.map((l) => l.l)));

  schreibe(
    OUT,
    JSON.stringify({
      stand: new Date().toISOString().slice(0, 10),
      quelle: { name: "Limitless", url: "https://play.limitlesstcg.com/tournaments/completed?game=OP" },
      minPartien: M.MIN_PARTIEN,
      namen: Object.fromEntries(Object.entries(alleNamen).filter(([id]) => gezeigt.has(id))),
      sets,
    }),
  );

  for (const s of sets) {
    console.log(`\n${s.set}: ${s.turniere} Turniere, ${s.spieler} Spieler, ${s.von} bis ${s.bis}`);
    for (const l of s.leader.filter((x) => x.st).slice(0, 12)) {
      const quote = ((100 * l.s) / (l.s + l.v)).toFixed(1);
      console.log(`  ${l.st} ${l.l.padEnd(9)} ${quote} % (${l.s}:${l.v})  gespielt ${(l.a * 100).toFixed(1)} %  Siege ${l.e}`);
    }
  }
  console.log(`\n${OUT} (${Math.round(fs.statSync(OUT).size / 1024)} KB), Archiv ${Math.round(fs.statSync(ARCHIV).size / 1024)} KB`);
}

module.exports = { leseLimit, auswahl, hole };

if (require.main === module) {
  main().catch((e) => {
    console.error(`Limitless nicht erreichbar: ${e.message}`);
    process.exit(1);
  });
}
