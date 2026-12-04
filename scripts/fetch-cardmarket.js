// Laedt die taeglichen Cardmarket-Export-Dateien fuer One Piece (Spiel-ID 18) nach data/.
// Diese Dateien stellt Cardmarket selbst oeffentlich bereit - kein API-Zugang, kein Scraping.
// Hinweis: www.cardmarket.com ist durch Cloudflare geschuetzt und liefert 403; der hier genutzte
// Datei-Server downloads.s3.cardmarket.com ist davon nicht betroffen.

const fs = require("fs");
const path = require("path");

const GAME_ID = 18; // One Piece
const BASE = "https://downloads.s3.cardmarket.com/productCatalog";
const TARGETS = [
  { url: `${BASE}/productList/products_singles_${GAME_ID}.json`, file: `cm_products_${GAME_ID}.json` },
  { url: `${BASE}/priceGuide/price_guide_${GAME_ID}.json`, file: `cm_prices_${GAME_ID}.json` },
  // Versiegelte Produkte (Booster, Displays, Decks). Gebraucht nur fuer ihre Namen: Die
  // Einzelkarten-Liste nennt eine Ausgabe bloss als Nummer (idExpansion). Ueber die
  // versiegelten Produkte derselben Ausgabe bekommt sie einen Namen - etwa 6723 =
  // "The World's Strongest Warriors (Asia Region Legal)".
  { url: `${BASE}/productList/products_nonsingles_${GAME_ID}.json`, file: `cm_nonsingles_${GAME_ID}.json` },
];

/// Mit Wiederholung: Der Datei-Server bricht gelegentlich mit ECONNRESET ab - am 04.12.
/// zweimal hintereinander. Ohne Wiederholung lagen dann neue Produkte neben alten Preisen.
async function download({ url, file }, versuche = 4) {
  const dataDir = path.join(__dirname, "..", "data");
  fs.mkdirSync(dataDir, { recursive: true }); // fehlt im frischen Checkout, weil nicht versioniert
  const target = path.join(dataDir, file);
  for (let versuch = 1; ; versuch++) {
    try {
      const res = await fetch(url);
      if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
      const buffer = Buffer.from(await res.arrayBuffer());
      JSON.parse(buffer.toString("utf8")); // halbe Datei? Dann lieber noch einmal
      fs.writeFileSync(target, buffer);
      console.log(`OK: ${file} (${(buffer.length / 1024 / 1024).toFixed(2)} MB)`);
      return;
    } catch (e) {
      if (versuch >= versuche) throw e;
      const pause = 3000 * versuch;
      console.warn(`  ${file}: ${e.cause?.code || e.message} - neuer Versuch in ${pause / 1000} s`);
      await new Promise((r) => setTimeout(r, pause));
    }
  }
}

(async () => {
  for (const t of TARGETS) await download(t);
  console.log("Fertig. Weiter mit: node scripts/import-cardmarket-prices.js");
})();
