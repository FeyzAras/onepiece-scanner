// Magic Commander in privaten Runden: Siegquote je Kommandeur von Playgroup.gg.
//
// Daten: oeffentliche Schnittstelle https://playgroup.gg/api/public/v1, Lizenz CC BY 4.0. Die
// App nennt Playgroup.gg als Quelle und verlinkt jeden Kommandeur auf seine Seite dort.
// Ohne Schluessel sind 60 Abrufe je Minute und 1.000 am Tag erlaubt - ein Durchgang braucht
// knapp 60. Die Webseiten selbst (etwa die Precon-Rangliste) duerfen nicht ausgelesen werden.

const G = require("./gemeinsam");
const { stufeFuer } = require("../meta");

const API = "https://playgroup.gg/api/public/v1/commanders";
const MIN_SPIELE = 100;
const GLAETTUNG = 100; // so viele gedachte durchschnittliche Spiele zaehlen mit

/**
 * Stufen nach geglaetteter Siegquote. Der Durchschnitt liegt bei rund 33 %, nicht bei 25 %:
 * Viele Runden haben drei Spieler. Die Grenzen treffen etwa die besten 5, 15, 40 und 75 Prozent.
 */
const STUFEN = [["S", 0.42], ["A", 0.37], ["B", 0.325], ["C", 0.28]];

function rangliste(eintraege) {
  // Bei frisch erschienenen Kommandeuren zaehlt Playgroup Siege manchmal schneller als Partien
  // (2026-12-26: 143 Siege in 142 Partien) - solche Eintraege sind nicht zu gebrauchen
  const gewertet = eintraege.filter((c) => c.id > 0 && c.game_played_count >= MIN_SPIELE && c.game_win_count <= c.game_played_count);
  const spiele = gewertet.reduce((s, c) => s + c.game_played_count, 0);
  const siege = gewertet.reduce((s, c) => s + c.game_win_count, 0);
  const mittel = spiele ? siege / spiele : 0.33;
  const liste = gewertet
    .map((c) => {
      const w = (c.game_win_count + GLAETTUNG * mittel) / (c.game_played_count + GLAETTUNG);
      return {
        n: c.name,
        st: stufeFuer(w, STUFEN),
        w: Number(w.toFixed(4)),
        s: c.game_win_count,
        v: c.game_played_count - c.game_win_count,
        el: c.global_elo,
        pi: c.pilot_count,
        u: /^https:\/\/playgroup\.gg\//.test(c.playgroup_url || "") ? c.playgroup_url : "https://playgroup.gg/commanders",
      };
    })
    .sort((a, b) => b.w - a.w || b.s + b.v - a.s - a.v || a.n.localeCompare(b.n));
  return { liste, spiele, mittel: Number(mittel.toFixed(4)) };
}

async function hole() {
  const alle = [];
  for (let seite = 1; seite <= 200; seite++) {
    const teil = await G.holeJson(`${API}?page=${seite}&limit=100`);
    if (!Array.isArray(teil)) throw new Error("Unerwartete Antwort von Playgroup");
    if (!teil.length) return alle;
    alle.push(...teil);
    await G.sleep(1100);
  }
  return alle;
}

/** [archiv]: {stand, roh} - die Zahlen werden dort einmal taeglich gerechnet, hier alle 3 Tage geholt. */
async function lade(archiv, { heute }) {
  const alt = archiv.stand ? (Date.parse(heute) - Date.parse(archiv.stand)) / 86400_000 : Infinity;
  if (alt >= 3) {
    try {
      Object.assign(archiv, rangliste(await hole()), { stand: heute });
      console.log(`  Playgroup: ${archiv.liste.length} Kommandeure ab ${MIN_SPIELE} Spielen, Mittel ${(archiv.mittel * 100).toFixed(1)} %`);
    } catch (e) {
      console.log(`  Playgroup: ${e.message} - bisheriger Stand bleibt`);
    }
  }
  if (!archiv.liste?.length) return [];
  return [
    {
      id: "CMD",
      name: "Commander",
      quelle: "playgroup",
      art: "commander",
      zeit: "alle",
      zeitName: "Alle Spiele",
      bis: archiv.stand,
      zahl: archiv.spiele,
      mittel: archiv.mittel,
      kommandeur: true,
      url: "https://playgroup.gg/commanders",
      liste: archiv.liste,
    },
  ];
}

module.exports = { MIN_SPIELE, STUFEN, rangliste, lade };
