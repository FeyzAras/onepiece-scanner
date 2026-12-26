// Liest das Objekt aus einer TypeScript-Datei der Form
//   const card: Card = { set: Set, name: { en: "Pikachu" }, hp: 60, ... }
//
// Bewusst ein eigener kleiner Leser statt eval: Die Dateien stammen aus einem fremden
// Projekt, und fremder Code soll hier nicht laufen. Verstanden werden Objekte, Listen,
// Texte, Zahlen, true/false/null und Namen ("Set" wird zu {ref: "Set"}).

function leseLiteral(quelle, start) {
  let i = start;

  const fehler = (was) => new Error(`${was} an Stelle ${i}: ${JSON.stringify(quelle.slice(i, i + 30))}`);

  function leer() {
    for (;;) {
      while (i < quelle.length && /\s/.test(quelle[i])) i++;
      if (quelle.startsWith("//", i)) {
        const ende = quelle.indexOf("\n", i);
        i = ende < 0 ? quelle.length : ende;
      } else if (quelle.startsWith("/*", i)) {
        const ende = quelle.indexOf("*/", i);
        if (ende < 0) throw fehler("Kommentar ohne Ende");
        i = ende + 2;
      } else return;
    }
  }

  function text() {
    const zeichen = quelle[i++];
    let t = "";
    for (;;) {
      if (i >= quelle.length) throw fehler("Text ohne Ende");
      const c = quelle[i++];
      if (c === zeichen) return t;
      if (c !== "\\") {
        t += c;
        continue;
      }
      const f = quelle[i++];
      if (f === "u") {
        const m = /^(?:([0-9a-fA-F]{4})|\{([0-9a-fA-F]+)\})/.exec(quelle.slice(i, i + 10));
        if (!m) throw fehler("Unbekanntes Zeichen");
        t += String.fromCodePoint(parseInt(m[1] || m[2], 16));
        i += m[0].length;
      } else if (f !== "\n") {
        t += { n: "\n", t: "\t", r: "\r" }[f] ?? f;
      }
    }
  }

  function wort() {
    const m = /^[A-Za-z_$][\w$]*/.exec(quelle.slice(i, i + 80));
    if (!m) throw fehler("Unerwartetes Zeichen");
    i += m[0].length;
    return m[0];
  }

  function wert() {
    leer();
    const c = quelle[i];
    if (c === "{") {
      i++;
      const o = {};
      for (;;) {
        leer();
        if (quelle[i] === "}") {
          i++;
          return o;
        }
        let name;
        if (quelle[i] === '"' || quelle[i] === "'") name = text();
        else if (/\d/.test(quelle[i])) {
          name = /^\d+/.exec(quelle.slice(i, i + 20))[0];
          i += name.length;
        } else name = wort();
        leer();
        if (quelle[i] === ":") {
          i++;
          const w = wert();
          if (name !== "__proto__") o[name] = w;
        } else o[name] = { ref: name }; // Kurzform { set }
        leer();
        if (quelle[i] === ",") i++;
        else if (quelle[i] !== "}") throw fehler("Komma erwartet");
      }
    }
    if (c === "[") {
      i++;
      const l = [];
      for (;;) {
        leer();
        if (quelle[i] === "]") {
          i++;
          return l;
        }
        l.push(wert());
        leer();
        if (quelle[i] === ",") i++;
        else if (quelle[i] !== "]") throw fehler("Komma erwartet");
      }
    }
    if (c === '"' || c === "'" || c === "`") {
      let t = text();
      // "erster Teil" + "zweiter Teil"
      for (leer(); quelle[i] === "+"; leer()) {
        i++;
        leer();
        t += text();
      }
      return t;
    }
    const zahl = /^-?\d+(\.\d+)?/.exec(quelle.slice(i, i + 30));
    if (zahl) {
      i += zahl[0].length;
      return Number(zahl[0]);
    }
    const w = wort();
    if (w === "true") return true;
    if (w === "false") return false;
    if (w === "null" || w === "undefined") return null;
    return { ref: w };
  }

  return wert();
}

/** Das Objekt hinter "const <name>: <Typ> = {...}". */
function leseObjekt(quelle) {
  const m = /\bconst\s+\w+\s*(?::\s*[\w<>[\]., ]+)?\s*=\s*(?=[{[])/.exec(quelle);
  if (!m) throw new Error("Kein Objekt gefunden");
  return leseLiteral(quelle, m.index + m[0].length);
}

/** Geht ein tar-Archiv durch und ruft [fn](pfad, buffer) fuer jede Datei auf. */
function ausTar(b, fn) {
  let p = 0;
  let langerName = null;
  const text = (von, bis) => b.toString("utf8", von, bis).replace(/\0[\s\S]*$/, "");
  while (p + 512 <= b.length) {
    const name = text(p, p + 100);
    if (!name) break;
    const vorsatz = text(p + 345, p + 500);
    const groesse = parseInt(text(p + 124, p + 136).trim() || "0", 8);
    const art = String.fromCharCode(b[p + 156]);
    const inhalt = b.subarray(p + 512, p + 512 + groesse);
    if (art === "x") {
      const m = /\d+ path=([^\n]+)\n/.exec(inhalt.toString("utf8"));
      if (m) langerName = m[1];
    } else if (art === "L") {
      langerName = inhalt.toString("utf8").replace(/\0[\s\S]*$/, "");
    } else {
      if (art === "0" || art === "\0") fn(langerName ?? (vorsatz ? `${vorsatz}/${name}` : name), inhalt);
      langerName = null;
    }
    p += 512 + Math.ceil(groesse / 512) * 512;
  }
}

module.exports = { leseLiteral, leseObjekt, ausTar };
