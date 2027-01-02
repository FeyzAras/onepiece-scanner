# TCG Scanner

Kamera auf eine Sammelkarte halten — sie wird **automatisch erkannt** und landet mit echtem
Cardmarket-Preis in deiner Sammlung. Kein Knopfdruck pro Karte. Für **One Piece**, **Magic: The
Gathering**, **Pokémon**, **Disney Lorcana**, **Dragon Ball Super Fusion World** und **Final Fantasy**.

---

## 📲 Aufs Handy laden

### ⬇️ [**onepiece-scanner-arm64.apk herunterladen**](https://github.com/FeyzAras/onepiece-scanner/releases/latest/download/onepiece-scanner-arm64.apk)

Diesen Link am **Handy** antippen — er zeigt immer auf die neueste Fassung, ohne Umweg über
die Release-Seite. (Die Datei heißt aus alter Gewohnheit nach One Piece; sie enthält alle Spiele.) Eine Datei für aktuelle Android-Geräte (arm64, auch Samsung S24), rund 40 MB.

Beim allerersten Mal fragt Android nach der Erlaubnis, Apps aus dieser Quelle zu installieren
→ erlauben, zurück, installieren. Play Protect meldet „unbekannter Entwickler"
→ *Trotzdem installieren*. Danach genügt Antippen.

> **Updates legen sich über die alte Fassung — die Sammlung bleibt erhalten.**
> Nicht vorher deinstallieren, das würde sie löschen.
>
> Ab Version 0.9.0 meldet die App neue Versionen selbst und installiert sie auf Antippen.
> Der Link oben ist dann nur noch für die Erstinstallation nötig.

Alle Fassungen: [Releases](https://github.com/FeyzAras/onepiece-scanner/releases) ·
Bedienung: [ANLEITUNG.md](ANLEITUNG.md) ·
Für Entwickler: [ENTWICKLUNG.md](ENTWICKLUNG.md)

Es gibt die App auch als **Web-Version** zum Ausprobieren ohne Installation:
**[feyzaras.github.io/onepiece-scanner](https://feyzaras.github.io/onepiece-scanner/)** —
funktioniert in jedem Browser, hat aber eine langsamere Texterkennung, nicht alle Funktionen und kennt
nur One Piece.

---

## Sechs Spiele, eine App

Beim Start wählst du das Spiel. Jedes hat seine **eigene Sammlung**, eigene Ordner, Wunschliste, Decks
und eigenen Preisalarm. Die Reihenfolge legst du selbst fest, und Spiele, die du nicht spielst, blendest du
aus. Bleibt nur eines übrig, öffnet die App es direkt.

| | One Piece | Magic | Pokémon | Lorcana | Dragon Ball | Final Fantasy |
| --- | --- | --- | --- | --- | --- | --- |
| Karten im Katalog (Drucke) | 5.247 | 103.854 | 21.439 | 3.556 | 4.615 | 5.692 |
| Scannen, Sammlung, Preise, Preisverlauf, Alarm | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Eigene Decks mit Regelprüfung | ✓ | 9 Formate, mit Bannliste | Standard, Expanded | Core, Infinity | ✓ | ✓ |
| Ranglisten in der App | Siegquote, Platzierungen | Commander, cEDH und 8 weitere Formate | Standard, Expanded | nur ältere Turniere | – (Links) | – (Links) |
| Foil / Reverse Holo mit eigenem Preis | – | ✓ | ✓ | ✓ | – | ✓ |

**Magic** hat dazu alle **Precon-Decks** (752, davon 186 Commander-Decks) mit Inhalt, heutigem Wert und
dem, was du davon schon besitzt. Die **Commander-Rangliste** beruht auf 1,3 Millionen Partien.

Die Karten der anderen fünf Spiele lädt die App beim ersten Öffnen (Magic 4,7 MB, die anderen unter
0,5 MB). Danach funktionieren Scannen und Suchen auch ohne Netz.

---

## Was die App kann

Am Beispiel One Piece — die anderen Spiele funktionieren genauso, soweit nichts anderes dabeisteht.

**Scannen ohne Knopfdruck** — Kamera läuft, solange der Scan-Reiter offen ist; Karte in den
Rahmen halten genügt. Ist es zu dunkel, schaltet ein Knopf die Lampe des Handys ein.

**Erkennung über die Kartennummer** statt über den Namen. Der Name reicht nicht: Viele Karten
heißen gleich, und Namen anderer Karten stehen im Effekttext — beim Scannen von „Snake Dance"
wurden früher reihum „Gina" und „Portgas.D.Ace" erkannt. Die aufgedruckte Nummer (`OP07-055`) ist
dagegen eindeutig. Dieselbe Nummer muss zweimal gelesen werden, bevor die Karte übernommen wird.

**Richtiges Artwork** — Zu über 1.100 Kartennummern gibt es mehrere Motive: Normalversion,
Parallelen, SP-Karten, Nachdrucke, bei identischer Nummer und identischem Namen. Der Katalog kennt
alle 5.247 Motive bis OP18 und EB05. Welches vor der Kamera liegt, entscheidet ein
Bild-Fingerabdruck, vorab für jedes Motiv berechnet und zur Laufzeit mit dem Kamerabild verglichen.
Im Zweifel nimmt die App die Normalversion, in den Kartendetails stellt man per Bild um.

**Karte von Hand hinzufügen** — Suche nach Name, Nummer, Set oder Seltenheit („newgate sp"), jedes
Motiv mit Bild, Anzahl und Ordner wählen. Für Karten, die sich nicht scannen lassen.

**Echte Cardmarket-Preise** — Trendpreis, täglich aktualisiert, wie bei Scryfall. Cardmarket
führt pro Kartennummer oft mehrere Versionen (Booster-Druck, Parallele, Nachdrucke, Promos,
asiatische und japanische Auflage) mit weit auseinanderliegenden Preisen — OP17-040 etwa viermal
zwischen 0,06 € und 74 €. In den Kartendetails steht **jede Version mit dem Namen ihrer
Cardmarket-Ausgabe und ihrem Preis**; man tippt die eigene an. Von sich aus wählt die App die
englische Ausgabe, aus der das Motiv stammt, und sagt, wie sicher das war.

**Angebote aus Deutschland** — ein Knopf in den Kartendetails öffnet die Cardmarket-Produktseite
genau der Version, nach der sich der Preis richtet, mit dem Filter „Verkäufer aus Deutschland" —
als Browser-Tab über der App, ohne Anmeldung. Dort stehen alle Angebote live, mit Zustand und
Sprache; ein Pfeil an jeder Version öffnet deren Seite zum Vergleichen. Ist die Seite einer
Version nicht sicher bekannt, öffnet sich die Übersicht aller Versionen der Karte — geraten wird
nicht.

**Sammlung** — Ordner, Dubletten-Zähler (×3), Suche über Name/Nummer/Set, Sortierung nach zuletzt
gescannt, Name, Set oder Preis. Karten lassen sich im Vollbild vergrößern. Bleibt dauerhaft
gespeichert. Weitere gleiche Karten kommen mit **Plus** dazu, direkt nach dem Scannen oder in den
Kartendetails. Mehrere Karten lassen sich markieren und zusammen in einen anderen Ordner verschieben, kopieren
oder entfernen — und alles Entfernte steht im Verlauf **Gelöschte Karten**, aus dem man es zurückholt. Beim
Kopieren entscheidet man, ob es dieselbe Karte in zwei Ordnern ist (🔗, zählt einmal) oder ein weiteres Exemplar.
Eine Obergrenze gibt es nicht.

**Sprache und Zustand** — je Exemplar, mit den Stufen von Cardmarket. Im Scanner einmal einstellen, was
gerade dran ist („Deutsch · NM"), oder später für viele Karten auf einmal. Bei Magic, Pokémon und Lorcana
liest der Scanner das Sprachkürzel mit, wenn es erkennbar ist.

**Tauschliste** — Karten zum Tauschen markieren, die Liste mit Preisen als Text verschicken, beim Tauschen
den Wert der angetippten Karten sehen und sie danach mit einem Tipp austragen.

**Exportieren** — die ganze Sammlung oder einen Ordner als **Cardmarket-Datei** (Produktnummer
je Version, Anzahl, Sprache, Zustand — für den Bestands-Upload über TCGPowerTools), als **Wunschliste** für
Cardmarkets „Wants", als **Excel-Tabelle** oder als **Sicherung**, die sich verlustfrei wieder
einlesen lässt. Geordnet nach Seltenheit oder nach Set. Speichern landet direkt im Ordner „Download".

**Automatische Sicherung** — einmal einen Ordner wählen, danach legt die App nach jeder Änderung selbst eine
Datei je Spiel ab, ohne Konto. Nach einer Neuinstallation holt man sie mit einem Tipp zurück.

**Alle Karten** — eigener Reiter mit dem ganzen Katalog, wie die Suche bei Cardmarket: „op18"
zeigt alle OP-18-Karten samt SP-Karten aus dem Display, sortiert nach Preis, Name, Nummer oder
Seltenheit, gefiltert nach Seltenheit, Farbe, Typ, Motiv, Besitz und Preisspanne.

**Preisänderungen und Preisalarm** — welche Karten deiner Sammlung seit gestern, 7 oder 30 Tagen
teurer oder günstiger wurden, mit eigener Spanne („Bulk wird wertvoll": heute ab 1 €, um
mindestens 0,50 € gestiegen). Auf Wunsch eine Mitteilung aufs Handy, sobald eine Karte um einen
selbst gewählten Betrag teurer wird — auch wenn sie dafür mehrere Tage braucht.

**Zielpreis je Karte** — „melde dich, wenn diese Karte höchstens 3 € kostet" oder mindestens 20 €. Geht auch
für Karten, die man noch nicht hat, und ohne den allgemeinen Preisalarm.

**Übersicht** — der Wert deiner Sammlung als Kurve, zurück bis Oktober 2026, mit Veränderung
seit 7 und 30 Tagen. Je Set der Fortschritt („OP01 · Romance Dawn — 87 von 175") und daneben der zum
**Master-Set** mit allen Motiven und Foils, jeweils mit den fehlenden Karten und was sie kosten. In den
Kartendetails die Preiskurve jeder einzelnen Karte.

**Wunschliste** — Karten vormerken, mit den Kosten zum heutigen Preis. Fehlende Karten eines
Sets oder Turnierdecks mit einem Tipp übernehmen, als Deckliste an Händler schicken. Scannst du
eine gesuchte Karte, wird sie automatisch abgehakt.

**Listen einlesen** — Sicherungsdatei, eigener CSV-Export, Deckliste (`4xOP01-001 …`), eine
Nummer je Zeile, ein Cardmarket-Bestandsexport oder die eigene Cardmarket-Datei (samt Versionswahl). Das Format wird selbst erkannt, schief
geschriebene Nummern (`OP1-1`, `OPO1-001`) werden korrigiert, und vor dem Übernehmen zeigt eine
Vorschau, was erkannt wurde und was nicht. Ein Fehlgriff lässt sich rückgängig machen.

**Meta** — die Tierlist der Leader mit Rang und Stufen S bis D, aus wählbarer Quelle: nach
Siegquote aus Online-Turnieren (Limitless, mit der Bilanz gegen jeden häufigen Gegner) oder nach
Platzierungen aus Turnieren vor Ort (onepiecetopdecks.com). Dazu die Turniere und Decklisten des
aktuellen Sets. Oben stehen immer die Besten; auf Wunsch zuerst, was du mit deinen Karten bauen
kannst. Filter nach Set, Leader, Farbe und Besitz. EGMAN, OPlayTCG und TCG Matchmaking öffnen sich
von dort im Browser.

**Decks** — rund 5.500 Turnierdecks aus allen Sets (OP01–OP18), englisches und japanisches Format.
Für jedes Deck ein Balken, wie viele Karten davon du besitzt; in der Deckliste steht je Karte
„2/4" — was du hast und was das Deck braucht.

**Eigene Decks** — Leader wählen, Karten hinzufügen (nur was zum Leader passt), laufende Prüfung
nach den offiziellen Regeln: 50 Karten, höchstens 4 je Nummer samt Alt-Arts, Farben des Leaders,
Sonderregeln einzelner Leader. Dazu Kostenkurve, Abgleich mit der Sammlung, fehlende Karten auf
die Wunschliste, Teilen und Einfügen als Deckliste. Karten lassen sich in ein anderes Deck kopieren oder
verschieben, ganze Decks duplizieren. Ein Turnierdeck lässt sich als Vorlage übernehmen. Die Prüfung ist an 4.918 echten Turnierdecks getestet.

**Spielprotokoll** — nach der Partie Ergebnis, Deck des Gegners und eine Notiz eintragen. Daraus entsteht die
eigene Siegquote je Deck und je Gegner. Geht in allen Spielen, bei Commander mit mehreren Gegnern.

**Japanische Karten** — funktionieren ohne Zusatzschritt, weil die Kartennummer auch dort
lateinisch aufgedruckt ist. 115 Karten, die nie auf Englisch erschienen sind, sind zusätzlich im
Katalog und entsprechend gekennzeichnet.

---

## Aufbau des Projekts

| Ordner | Inhalt |
| --- | --- |
| `android_app/` | Die Android-App (Flutter). Hauptvariante. |
| `docs/` | Die Web-Version (PWA), wird von GitHub Pages ausgeliefert |
| `scripts/` | Datenpflege: Kartenkatalog, Preise, Bild-Fingerabdrücke, Decklisten; `scripts/spiele/` für die anderen fünf Spiele |
| `data/` | Zwischenstände der Datenpipeline (nicht versioniert) |
| `.github/workflows/` | Tägliche Aktualisierung von Preisen, Decklisten und den Daten der weiteren Spiele |
| Branch `daten` | Karten, Preise und Ranglisten der fünf weiteren Spiele, wird täglich ersetzt |

### Technik

Flutter + `camera` (Live-Bildstrom) + **Google ML Kit Text Recognition** — Texterkennung läuft
direkt auf dem Gerät, ohne Cloud und ohne Internetverbindung. Kartenkatalog und Preise von
One Piece liegen als Asset in der App, die der anderen Spiele lädt sie beim ersten Öffnen und hebt sie
auf dem Gerät auf. Kartenbilder werden nachgeladen und zwischengespeichert.

---

## Selbst bauen

```bash
cd android_app
flutter pub get
flutter test                        # 690 Tests, laufen ohne Gerät
(cd android && ./gradlew :app:testDebugUnitTest)  # 27 Kotlin-Tests des Preisalarms
npm run test:data                   # 94 Tests der Datenaufbereitung (aus dem Hauptordner)
flutter build apk --release --split-per-abi
# Ergebnis: build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Signiert wird mit dem Schlüssel, den `android_app/android/key.properties` nennt. Beides liegt nicht im
Repo, und ohne die Datei bricht der Release-Build ab (Hintergrund in [ENTWICKLUNG.md](ENTWICKLUNG.md)).
Eine APK mit einem anderen Schlüssel lässt sich nicht über die veröffentlichte App installieren.

### Daten aktualisieren

```bash
npm install
npm run data:all     # One Piece: Katalog, Preise, Bild-Fingerabdrücke, Decks, verteilen
npm run data:spiele  # die anderen fünf Spiele
npm test             # Erkennungslogik und Preise prüfen
```

Einzelne Schritte: `data:catalog`, `data:prices`, `data:hashes`, `data:decks`, `data:meta`, `data:sync`.
Ein erneuter `data:catalog`-Lauf übernimmt vorhandene Preise und Fingerabdrücke, statt sie zu
verwerfen.

---

## Datenquellen

**One Piece**

| Was | Quelle |
| --- | --- |
| Kartenkatalog | [`one-piece-card-game-json`](https://www.npmjs.com/package/one-piece-card-game-json) (npm) |
| Kartenbilder | [en.onepiece-cardgame.com](https://en.onepiece-cardgame.com) (offizielle Bandai-Seite) |
| Preise | [Cardmarket](https://www.cardmarket.com) — die täglichen Export-Dateien, die Cardmarket selbst veröffentlicht und ausdrücklich zur Nutzung in eigenen Anwendungen freigibt |
| Turnierdecks | [onepiecetopdecks.com](https://onepiecetopdecks.com) — automatisierte Zugriffe laut `robots.txt` erlaubt. Die Seitenliste kommt aus der Sitemap, gelesen wird einmal täglich mit Pause zwischen den Seiten |
| Siegquoten, Online-Turniere | [Limitless](https://play.limitlesstcg.com) — über die [öffentliche Schnittstelle](https://docs.limitlesstcg.com/developer.html), jedes Turnier wird nur einmal geholt |

**Die weiteren Spiele** — Preise stammen überall aus Cardmarkets täglichen Export-Dateien

| Was | Quelle |
| --- | --- |
| Magic: Karten und Bilder | [Scryfall](https://scryfall.com) |
| Magic: deutsche Namen, Größe der Grundsets, Precons | [MTGJSON](https://mtgjson.com) (MIT) |
| Magic: Siegquoten der Commander | [Playgroup.gg](https://playgroup.gg) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), geglättet und in Stufen eingeteilt |
| Magic: Turnieranteile und Decklisten | [MTGTop8](https://mtgtop8.com) |
| Pokémon: Karten und Bilder | [TCGdex](https://tcgdex.dev) (MIT) |
| Lorcana: Karten | [LorcanaJSON](https://lorcanajson.org) (MIT) |
| Pokémon, Lorcana: Turniere | [Limitless](https://play.limitlesstcg.com) |
| Fusion World, Final Fantasy: Karten und Bilder | [TCGCSV](https://tcgcsv.com) |

Dieses Projekt ist ein privates Hilfsmittel und steht in keiner Verbindung zu den genannten Seiten oder
den Herstellern der Spiele. Spiele, Namen, Logos und Kartenbilder gehören ihren jeweiligen Rechteinhabern.

---

## Bekannte Grenzen

- **Foil und Reverse Holo erkennt die Kamera nicht.** Dafür gibt es im Scanner einen Schalter.
- **Magic: Die Ausgabe steht nur winzig auf der Karte.** Ist die Zeile unten links nicht lesbar, stimmt
  die Karte, die Ausgabe ist aber ein Vorschlag — ein Tipp auf „Andere Ausgabe wählen" berichtigt sie.
- **Lorcana hat keine aktuellen freien Turnierdaten** (die neuesten sind vom November 2025), **Dragon
  Ball und Final Fantasy gar keine freie Rangliste.** Dort führen Links zu den Tierlists im Browser.
- **Dragon Ball heißt hier Fusion World.** Das ältere Spiel „Masters" fehlt.
- **Final Fantasy: Full-Art-Karten tragen dieselbe Nummer wie die normalen.** Die App trägt die normale ein,
  umgestellt wird in den Kartendetails. Die Sperrliste prüft sie nicht.
- **Precons haben keine eigene Rangliste.** Angezeigt wird, wie gut ihr Commander in allen Decks
  abschneidet.
- **Magic-Karten unter 50 Cent und Pokémon-Karten unter 20 Cent haben keine Preiskurve.**

Die folgenden Punkte betreffen vor allem One Piece:

- **Preise sind tagesaktuell, aber nicht in Echtzeit.** Eine GitHub Action holt sie einmal täglich,
  die App lädt sie beim Start. Innerhalb eines Tages ändern sie sich nicht — Cardmarkets
  Trendpreis tut das ohnehin nicht stündlich.
- **Die automatische Version ist ein Vorschlag.** Innerhalb einer Cardmarket-Ausgabe heißen alle
  Versionen einer Nummer gleich; welche Normalversion und welche Parallele ist, wird über den Preis
  abgeleitet (die teurere ist die Parallele). 85 % der Motive sind so eindeutig oder als Paar
  zugeordnet, der Rest ist als unsicher gekennzeichnet — und jede Version ist mit Namen wählbar.
  Für einige Turnier- und Sammelmotive findet sich keine passende Version; dort wählt man selbst.
- **Bis Version 0.12 waren die Preise von OP05 bis OP16 und EB01 bis EB03 japanisch bzw.
  asiatisch** (Cardmarket legt diese Ausgaben zuerst an). Seit 0.13.0 englisch; der Preisverlauf
  vor dem 24.11.2026 lässt sich nicht nachträglich korrigieren.
- **Preise in der App ohne Länderfilter.** Die Export-Dateien enthalten europaweite Aggregate
  (Trend, Durchschnitt, Tiefstpreis). Japanische und asiatische Auflagen führt Cardmarket als
  eigene Ausgaben — die sind wählbar. Verkäuferland und Zustand gibt es nur auf Angebotsebene, und
  dorthin führt nur die API, die für neue Anträge geschlossen ist. Deshalb öffnet „Angebote aus
  Deutschland" Cardmarkets eigene Seite, statt die Angebote in der App zu zeigen.
- **Ranglisten sind eine eigene Auswertung.** Rang und Stufen rechnet das Projekt aus den
  Turnierergebnissen; die Tierlists anderer Seiten sehen anders aus. EGMAN, OPlayTCG und TCG
  Matchmaking lassen keine automatischen Abrufe zu und öffnen sich deshalb nur im Browser.
- **Deckprüfung ohne Sperrliste.** Verbotene oder begrenzte Karten stehen nicht in den Daten;
  vor einem Turnier die offizielle Liste ansehen.
- **Artwork-Erkennung an echten Fotos ungemessen** — geprüft an allen 3.293 Motiven mit
  Fingerabdruck und simuliertem Kamerarauschen (bei 10 Bit: 94 bis 98 % richtig, falsche Motive
  praktisch nie), aber nicht mit Fotos bei Zimmerlicht.
- **Neue Sets kommen mit einer neuen App-Version** — Preise und Versionen werden täglich
  nachgeladen, der Kartenkatalog (Bilder, Namen) steckt in der App.
- **Cardmarket nimmt von privaten Konten keine Datei an.** Die Cardmarket-Datei der App geht über
  TCGPowerTools hoch; die Wunschliste passt als Text direkt in Cardmarkets „Wants".
- **Der Preisalarm prüft auf dem Handy**, alle 6 Stunden — keine Server-Nachricht. Im
  Energiesparmodus kann Android die Prüfung verschieben.
- **Preisänderungen ohne eigene Versionswahl.** Der Verlauf gilt für die automatisch zugeordnete
  Version; Karten mit selbst gewählter Version fehlen in der Liste (der Alarm prüft sie).
- Die Web-Version hat die neuen Tabs (Sammlung, Decks) nicht; sie ist die ältere, einfachere Fassung.
