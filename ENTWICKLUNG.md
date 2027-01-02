# Entwicklerhandbuch

Dieses Dokument richtet sich an jemanden, der das Projekt übernimmt — Mensch oder KI. Es erklärt
nicht nur *was* gebaut wurde, sondern *warum es so gebaut wurde*, welche Wege nicht funktionieren,
und wo die Fallstricke liegen. Die Bedienung steht in [ANLEITUNG.md](ANLEITUNG.md), der Überblick
in [README.md](README.md).

---

## 1. In zwei Minuten startklar

```bash
# Android-App bauen
cd android_app
flutter pub get
flutter test                                  # 690 Tests, laufen ohne Gerät (14 weitere mit SPIEL_DATEN)
(cd android && ./gradlew :app:testDebugUnitTest)  # 27 Kotlin-Tests: Rechnung des Preisalarms
flutter build apk --release --split-per-abi   # -> build/app/outputs/flutter-apk/

# Daten aktualisieren
npm install
npm run data:all     # One Piece: Katalog, Preise, Bild-Fingerabdrücke, Decks, verteilen
npm run data:spiele  # Magic, Pokémon, Lorcana, Fusion World, Final Fantasy -> data/spiele
npm test             # prüft Erkennungslogik und Preise
```

### Werkzeugkette auf dem ursprünglichen Rechner

Auf dem Entwicklungsrechner war **nichts** installiert — kein Node, kein Git, kein Java, kein
Flutter. Alles liegt portabel unter `C:\Users\<Benutzer>\Dev\.toolchain\`:

| Werkzeug | Pfad | Version |
| --- | --- | --- |
| Node + npm | `.toolchain/node/` | 24.21 |
| Git | `.toolchain/git/cmd/git.exe` | 2.56 |
| GitHub CLI | `.toolchain/gh/bin/gh.exe` | 2.102 |
| JDK | `.toolchain/jdk17/` | Temurin 17 |
| Android SDK | `.toolchain/android-sdk/` | API 36, build-tools 36 |
| Flutter | `.toolchain/flutter/` | 3.47.6 |

`.toolchain/env.ps1` setzt alle Pfade. In jeder PowerShell-Sitzung einmal:

```powershell
. C:\Users\<Benutzer>\Dev\.toolchain\env.ps1
```

Nichts davon liegt in der Systemumgebung — ohne dieses Skript findet die Shell die Werkzeuge nicht.

---

## 2. Aufbau

```
android_app/          Die Android-App (Flutter) — das eigentliche Produkt
  lib/
    main.dart           Start und Farbschema
    spiel_auswahl.dart  Startseite: Welches Spiel? Öffnet das einzige eingeblendete von selbst
    spiel_logo.dart     Logo eines Spiels aus assets/logos auf passender Platte
    spiele_ordnung.dart Eigene Reihenfolge der Spiele, Ausgeblendetes — ohne UI
    spiele_ordnung_view.dart Seite „Kartenspiele anpassen": ziehen, ein- und ausblenden
    home_page.dart      Ein geöffnetes Spiel: Navigation, Zustand, Zusammenspiel der Teile
    spiel.dart          Die sechs Spiele und alles, worin sie sich unterscheiden
    spiel_daten.dart    SpielLager: Karten, Preise, Ranglisten laden und aufheben (Branch „daten")
    druck_karte.dart    Katalog der weiteren Spiele: Set, Spielkarte, Druck, Suche
    spiel_matcher.dart  Erkennung für die weiteren Spiele
    final_fantasy.dart  Kartennummern von Final Fantasy („Re-137C/16-099C") lesen
    spiel_decks.dart    Formate, Deckregeln, Decklisten lesen und schreiben — ohne UI
    spiel_decks_view.dart, spiel_deck_editor.dart, spiel_deck_teile.dart
                        Reiter „Decks" der neuen Spiele, Editor, gemeinsame Bausteine
    spiel_meta.dart, spiel_meta_ordnung.dart, spiel_meta_view.dart
                        Ranglisten je Format: Modell, Ordnen, Ansicht
    spiel_precon_view.dart Magic-Precons mit Wert und Besitz
    spiel_import.dart   Listen der neuen Spiele einlesen
    spiel_einrichtung.dart Anzeige beim ersten Laden eines Spiels
    ausgaben_wahl.dart  „Welche Ausgabe hast du?" mit Foil-Umschalter
    auswahl_teile.dart  Filterknöpfe, Auswahl-Blätter, Suchfeld
    quellen_view.dart   Seite „Quellen und Hinweise"
    app_update.dart     Version und Update-Hinweis, gemeinsam für alle Spiele: wann nachgesehen wird, wann er aufgeht
    scanner_view.dart   Kamera, Lampe, Texterkennung, Statuszeile
    scan_ablauf.dart    Wann eine gelesene Karte in die Sammlung geht — ohne UI, ohne Uhr
    sparsame_kamera.dart Kamera-Plugin, das nur gebrauchte Bilder umwandelt
    card_matcher.dart   Erkennung: Kartennummer -> Karte, Artwork-Auswahl
    image_hash.dart     Bild-Fingerabdruck (dHash) aus dem Kamerabild
    card_model.dart     Kartendaten und Preis-Datenmodell, Motiv-Platz (-ALT, -ALTk)
    card_versions.dart  Cardmarket-Versionen je Nummer: Modell, Datei, Speicher, Gruppierung
    karten_suche.dart   Katalogsuche (Name, Nummer, Set ...) und Seite "Karte hinzufügen"
    karten_katalog.dart Reiter „Karten": sortieren und filtern — ohne UI
    karten_view.dart    Reiter „Karten": Suche, Sortierung, Set, Filterblatt
    karten_details.dart Detailblatt einer Katalogkarte, KartenUmgebung (Preis, Besitz, Verlauf ...)
    collection_view.dart Sammlung: Raster, Suche, Sortierung, Kartendetails
    ordner_logik.dart   Karten verschieben, kopieren, aus einem Ordner nehmen — ohne UI
    anzahl_blatt.dart   Blatt „Wie viele?" für Sammlung und Decks
    collection_store.dart Dauerhafte Speicherung (Ordner, Scans, Versionswahl, Sicherung)
    collection_export.dart Export-Formate: Cardmarket-CSV, Wunschliste, Excel-Tabelle, JSON-Sicherung
    export_blatt.dart   Export-Blatt: Umfang (Sammlung/Ordner), Format, Speichern/Teilen/Kopieren
    datei_ablage.dart   Brücke zu DateiChannel.kt: in „Download" speichern, öffnen, teilen
    cardmarket_link.dart Angebote auf Cardmarket: Produktseite je Version (Filter Deutschland), Ersatzwege, Knopf, Brücke zu LinkChannel.kt
    preis_aenderungen.dart Preisänderungen je Karte aus dem Verlauf, Filter, Sortierung — ohne UI
    preis_aenderungen_view.dart Seite „Preisänderungen", Zielpreise, Spannen-Blatt, Preisalarm-Blatt
    preis_alarm.dart    Preisalarm: Einstellungen, Dateien zur Kotlin-Prüfung, MethodChannel
    zielpreis.dart      Zielpreis je Karte als gemeinsames Modell (ChangeNotifier) — ohne UI
    zielpreis_view.dart Zeile im Kartenblatt, Blatt zum Setzen
    sicherung.dart      Automatische Sicherung: wann, was, Dateinamen, Aufräumen — ohne UI
    sicherung_view.dart Kachel auf der Startseite, Seite „Automatische Sicherung" mit Zurückholen
    collection_import.dart Listen einlesen — Formaterkennung und Zuordnung, ohne UI
    import_view.dart    Import-Blatt: Quelle, Vorschau, Zielordner, Einfügemodus
    csv_reader.dart     CSV zerlegen (Quoting, Trennzeichen, Kodierung)
    update_service.dart Neue Version finden, herunterladen, prüfen
    update_view.dart    Update-Hinweis, Update-Blatt, Warnung bei abgelehntem Update
    app_installer.dart  Brücke zum Android-Installer (MethodChannel)
    overview_view.dart  Reiter „Übersicht": Wertverlauf, Set-Fortschritt, Set-Detail mit Master-Set
    price_history.dart  Preisverlauf je Set laden (Datei-Zwischenspeicher), Wertverlauf rechnen
    set_progress.dart   Set-Fortschritt rechnen, Set-Namen lesen — ohne UI
    line_chart.dart     Liniendiagramm, Preiskurve je Karte, Fortschrittsbalken (CustomPainter)
    wishlist.dart       Wunschliste als gemeinsames Modell (ChangeNotifier) — ohne UI
    wishlist_view.dart  Wunschlisten-Seite, Zusammenfassung, Stern zum Vormerken
    anzahl_regler.dart  Minus/Anzahl/Plus, Leiste „zuletzt gescannt" im Scanner
    angaben.dart        Sprache, Zustand, Tausch-Merker je Exemplar; Schreibweisen anderer Apps — ohne UI
    angaben_blatt.dart  Blatt zum Ändern dieser Angaben, Exemplar-Zeilen im Kartenblatt
    tauschliste.dart    Tauschliste: zusammenfassen, Wert, Text zum Verschicken — ohne UI
    tauschliste_view.dart Seite „Tauschliste"
    geloescht.dart      Verlauf der entfernten Karten, Plan fürs Zurückholen — ohne UI
    geloescht_view.dart Seite „Gelöschte Karten"
    decks_view.dart     Deck-Tab: Umschalter Meta | Meine Decks
    meta_view.dart      Meta: Quelle wählen, Tierlist, Decks, Turniere, Sortierung, Filter
    meta_model.dart     Ranglisten je Quelle und Set, MetaStore, Links zu den gesperrten Seiten
    meta_ordnung.dart   Ordnen und Eingrenzen der Meta, Besitzstufen — ohne UI
    deck_details.dart   Deck-Zeile, Decklisten-Blatt mit Abgleich, gemeinsame Bausteine
    deck_model.dart     Turnier-Decklisten einlesen und nachladen, Abdeckung durch die Sammlung
    my_decks.dart       Eigene Decks: Modell, Regelprüfung, Statistik, Text-Ein/Ausgabe — ohne UI
    deck_auswahl.dart   Karten im Deck markieren und in ein anderes kopieren oder verschieben, für beide Editoren
    my_decks_view.dart  Deckliste, Editor, Kartensuche, Leaderwahl, Kostenkurve
    spielprotokoll.dart Eigene Partien: Modell, Siegquote, Bilanz je Gegner, Vorschläge — ohne UI
    spielprotokoll_view.dart Kasten im Editor, Seite „Protokoll", Blatt zum Eintragen — für alle Spiele
    price_store.dart    Tagesaktuelle Preise nachladen
    netz_datei.dart     Eine Datendatei von One Piece laden, aufheben und neben der Oberfläche lesen
    widgets.dart        Gemeinsame Bausteine und Farben (inkl. geprüfter Diagrammfarben)
  assets/             cards.json, decks.json, meta.json, sets.json, versions.json (in die App eingebacken), logos/
  test/               rund 770 Tests, laufen ohne Gerät. app_test.dart startet die ganze App mit dem
                      echten One-Piece-Katalog, spiel_app_test.dart die anderen Spiele bei 360 dp
  android/app/src/main/kotlin/…/InstallChannel.kt, InstallStatusReceiver.kt
                      PackageInstaller-Sitzung für die Aktualisierung aus der App
  android/app/src/main/kotlin/…/DateiChannel.kt
                      Datei über MediaStore in „Download" legen und öffnen
  android/app/src/main/kotlin/…/SicherungChannel.kt
                      Ordner wählen und darin schreiben, lesen, löschen (Storage Access Framework)
  android/app/src/main/kotlin/…/LinkChannel.kt
                      Cardmarket-Seite als Browser-Tab (Custom Tab) über der App
  android/app/src/main/kotlin/…/PreisAlarm.kt, PreisAlarmLogik.kt, PreisAlarmSpiele.kt
                      Hintergrundprüfung (WorkManager), Mitteilung; die Rechnung ohne Android-Klassen;
                      Adressen und Mitteilungsnummern je Spiel
  android/app/src/test/kotlin/…/PreisAlarmLogikTest.kt, PreisAlarmSpieleTest.kt
                      JVM-Tests der Alarm-Rechnung (gradlew :app:testDebugUnitTest)

scripts/              Datenpflege (Node, läuft nur beim Entwickeln/in CI)
  spiele/             Datenlauf für Magic, Pokémon, Lorcana, Fusion World und Final Fantasy
docs/                 Web-Version (PWA) + die Datendateien, die die App nachlädt
data/                 Zwischenstände (nicht versioniert)
.github/workflows/    Tägliche Aktualisierung von Preisen, Decks und den Daten der weiteren Spiele
```

---

## 3. Die Datenpipeline

Dieser Teil gilt für One Piece. Die anderen Spiele haben eine eigene Kette, siehe
„Mehrere Kartenspiele" weiter unten.

Vier Schritte, **die Reihenfolge ist wichtig**:

```
1. scripts/build-db.js              npm-Paket -> data/cards.normalized.json (alle Motive)
2. scripts/fetch-cardmarket.js      Cardmarket-Exporte -> data/cm_*.json (Einzelkarten,
                                    Preise, versiegelte Produkte fuer die Ausgabe-Namen)
   scripts/import-cardmarket-prices.js  ordnet Preise den Motiven zu -> data/versions.json
                                    (Logik in cardmarket-zuordnung.js, Adressen der Produkt-
                                    seiten in cardmarket-adressen.js + cardmarket-ausgaben.json)
3. scripts/build-image-hashes.js    lädt ~2.200 Bilder, berechnet Fingerabdrücke
4. scripts/fetch-decks.js           Turnierdecks und Ranglisten nach Platz -> docs/data/decks.json
   scripts/fetch-meta.js            Turnierergebnisse von Limitless -> docs/data/meta.json
                                    (Ranglisten nach Siegquote; Rechnung beider in meta.js)
   scripts/build-price-file.js      schlanke Preisdatei -> docs/data/prices.json
   scripts/build-price-history.js   Verlauf je Set -> docs/data/history/<SET>.json
   scripts/sync-cards.js            verteilt alles an App und Web
```

`npm run data:all` macht das in der richtigen Reihenfolge. Die Datentests laufen mit
`npm run test:data` (Node, ohne Netz, mit einem Wegwerf-Git-Repository).

`build-db.js` schreibt seit v0.10.0 zusätzlich `data/sets.json` (Set-Code → Produktname) und
übernimmt `colors` als **Liste** sowie den `counter`-Wert. Vorher ging die zweite Farbe der
154 zweifarbigen Leader verloren. Seit v0.12.0 kommen die **`types`** dazu („East Blue",
„Straw Hat Crew") — die Deckprüfung braucht sie für Leader wie P-117 Nami, die nur einen Typ
erlauben.

**Alle Motive und ihre IDs (seit v0.13.0).** Bandais Katalog kennt 4.845 Drucke zu 2.785 Nummern;
bis v0.12 kam je Nummer nur die erste Alt-Art in den Katalog, 968 Motive fehlten — vor allem die
Nachdrucke aus „The Best" (PRB-01/02). Jetzt kommen alle mit, mit `produkt` und `produktSets`
(aus welchem Produkt das Motiv stammt). Die IDs sind heikel, weil gespeicherte Sammlungen auf sie
verweisen:

| Regel | Warum |
| --- | --- |
| Ein schon ausgeliefertes Bild behält seine ID — für immer. Register: der versionierte `android_app/assets/cards.json` (liegt auch in der GitHub Action vor) | Bei 234 Nummern ist die bisherige `-ALT` gar nicht das Motiv `_p1`. Ein Schema nach Bildnummer hätte gespeicherte Karten still umgedeutet |
| Neue Bilder: erste Normalversion → Nummer, erste Alt-Art → `-ALT`, alle weiteren → `-ALT2`, `-ALT3` … | wie bisher, nur ohne Verlust |
| `build-db.js` bricht ab, wenn eine ausgelieferte ID ihr Bild wechseln würde | lieber kein Katalog als ein still falscher |
| Doppelte japanische IDs (z. B. `OP01-114-ALT` dreimal): der **letzte** Eintrag behält die ID | genau den fand die App bisher; die anderen waren unerreichbar |

Der **Scanner** unterscheidet seit v0.14 alle Motive per Bild-Fingerabdruck (v0.13: nur
Normalversion und `-ALT`) — Messung und Regel in Abschnitt 4, „Artwork-Unterscheidung".

**Die Bandai-Quelle aktualisieren** (neue Sets wie OP18): `npm install one-piece-card-game-json@<Version>
--save-exact`, dann die ganze Pipeline inklusive `build-image-hashes.js` (braucht
`npm install --no-save sharp`; rechnet nur fehlende Fingerabdrücke). Das Paket hält die Version
exakt fest, damit die GitHub Action denselben Katalog baut wie der Rechner, mit dem die App gebaut
wurde. Stand v0.14: 0.2.63 (OP18, EB05) — bis dahin fehlten beide Sets ganz, der Scanner fand
OP18-Karten überhaupt nicht. Stand v0.17: 0.2.66 (ST-37, ST-38, P-163). Geprüft nach dem Update:
keine ID entfallen, kein Bild gewechselt.

Im **Set-Fortschritt** zählen als Alt-Arts nur Motive aus dem eigenen Produkt des Sets
(`SetProgress.gehoertZumSet`): Die Parallele aus dem OP01-Booster gehört zu OP01, der PRB-01-
Nachdruck derselben Nummer nicht — sonst wären OP01 bis OP10 durch 317 PRB-Motive nie komplett.

**Master-Set (seit v0.22.0).** Neben dem normalen Set zählt `SetProgress` alle Motive des Sets, und Karten
mit `fassungen == 3` doppelt (normal und Foil).

| Entscheidung | Begründung |
| --- | --- |
| `komplett` richtet sich weiter nur nach den Grundkarten | sonst wäre über Nacht kein Set mehr komplett, das es gestern war |
| Nur als Foil vorhanden: im normalen Set zählt die Karte, im Master-Set fehlt die normale | im normalen Set geht es um die Karte, im Master-Set um jede Fassung |
| Die Liste der fehlenden Karten entsteht erst beim Öffnen des Sets (`late final`) | gezählt wird bei jeder Änderung der Sammlung über alle Karten, bei Magic über 100.000. Foil-Objekte werden dabei nicht angelegt |
| Größe des Grundsets bei Magic: die aufgedruckte Zahl (Scryfall `printed_size`), sonst `baseSetSize` aus MTGJSONs `SetList` | seit Frühjahr 2023 steht keine Zahl mehr auf den Karten, und bei einigen älteren Sets fehlt sie bei Scryfall. Ohne Ersatz zählten bei 47 Sets alle Sondermotive zum normalen Set, Bloomburrow hatte 397 statt 281 Grundkarten |
| MTGJSONs Zahl gilt nur, wenn `istGrundset` sie bestätigt: Nummern davor fast lückenlos da, dahinter mindestens 40 % Zweitmotive — oder ein Booster-Set, dessen Grundset mindestens ein Viertel ausmacht | bei Commander-Decks nennt MTGJSON nur die neuen Karten (Bloomburrow Commander: 40 von 356), bei Secret Lair 1. Dort bliebe vom normalen Set fast nichts übrig. Fällt MTGJSON aus, gilt die Zahl vom Vortag |
| Karten ohne Preis stehen am Ende der Liste | vorher standen sie ganz oben, als wären sie die günstigsten |
| Eine gescannte Foil-Alt-Art hakt zuerst den Wunsch nach der Alt-Art ab, dann den nach der Normalversion | seit das Master-Set Motive einzeln auf die Wunschliste setzt, stehen beide oft gleichzeitig darauf |

**Produktnamen:** Seit OP-17 bzw. ST-31 schreibt Bandai „BOOSTER PACK -THE WORLD'S STRONGEST
WARRIORS-" und „STARTER DECK -RED Monkey.D.Luffy-". Die Übersicht zeigte deshalb „Booster Pack
-The World's …" und „STARTER DECK -RED …". `parseProduct` entfernt die Produktart und schreibt nur
noch ganz groß geschriebene Wörter um („PURPLE/BLACK" → „Purple/Black", „Monkey.D.Luffy" bleibt).

**Set-Namen** kommen aus dem Feld `card_sets` der Quelle („-ROMANCE DAWN- [OP-01]"). Ein einfacher
Mehrheitsentscheid wäre falsch: Nachdrucke stehen in fremden Produkten, und die EB04-Karten
stecken in zwei verschiedenen Boostern (OP-14 und OP-15). Gezählt wird deshalb nur ein Produkt,
dessen Code **mit dem Set beginnt**. Gibt es keins, bleibt der Name leer und die Produkte stehen
als „enthalten in". Promos heißen fest „Promokarten".

### Der Preisverlauf

`docs/data/prices.json` wird täglich überschrieben — jeder frühere Stand steht aber in der
Git-Historie. `build-price-history.js` holt alle Stände per `git log` / `git show` zurück, nimmt den
gerade geschriebenen Stand dazu und schreibt **je Set eine Datei**:
`{dates: [...], prices: {"OP01-001": [187, 185, null, ...]}}` — Cent als ganze Zahlen, an `dates`
ausgerichtet, `null` = kein Preis an diesem Tag. Doppelte Tage (am 06.10. dreimal committet):
der spätere Stand gewinnt.

Je Set eine Datei, weil die App nie alles braucht: Die Kartendetails laden nur das Set der Karte,
der Wertverlauf nur die Sets der Sammlung. Stand 14.11.2026: 36 Tage, 60 Dateien, zusammen 485 KB.
Nach einem Jahr werden es um die 300 KB je Set sein. Falls das stört: ältere Tage auf Wochenwerte
verdichten.

**Zwei Schutzmechanismen, die nicht entfernt werden dürfen:**

| Schutz | Wogegen |
| --- | --- |
| Abbruch bei flacher Git-Kopie (`git rev-parse --is-shallow-repository`) | GitHub Actions klont standardmäßig nur den letzten Commit. Ohne volle Historie schrumpfte der Verlauf auf einen Tag und überschriebe den vorhandenen. Der Workflow setzt deshalb `fetch-depth: 0` |
| Abbruch, wenn der neue Verlauf **kürzer** wäre als der vorhandene | fast immer ein Lesefehler, kein echter Datenstand. `--erzwingen` überschreibt bewusst |

In der App lädt `HistoryStore` die Dateien bei Bedarf und speichert sie **als Dateien** im
App-Verzeichnis, nicht in SharedPreferences — die Einstellungsdatei liegt bei Android vollständig
im Arbeitsspeicher. Gilt 6 Stunden als frisch; ohne Netz wird der alte Stand weiterbenutzt.

`WertVerlauf` rechnet, was die **heutigen** Karten an jedem Tag wert waren. Lücken werden
vorwärts gefüllt (sonst Einbrüche, die es am Markt nie gab); vor dem ersten bekannten Preis zählt
eine Karte nicht mit. **Bekannte Grenze:** Gerechnet wird mit der automatisch zugeordneten
Druckvariante. Für vom Nutzer gewählte Versionen gibt es keinen Verlauf — die Versionslisten
(`options`) werden nicht archiviert. Die App sagt das dazu.

### Wunschliste

Ein gemeinsames Modell (`Wunschliste` in `wishlist.dart`, ein `ChangeNotifier`) für alle Ansichten.
Ein gesetzter Stern erscheint dadurch sofort überall — auch in einer gerade geöffneten
Set-Ansicht, die als eigene Seite aufliegt und sonst nichts von der Änderung mitbekäme.

| Entscheidung | Begründung |
| --- | --- |
| Gespeichert in `collection_v2` unter `wishlist` | steckt damit ohne Zutun in der JSON-Sicherung, im Wiederherstellen und im Rückgängig nach einem Import. Leere Liste wird nicht geschrieben; ältere Stände ohne das Feld laden weiter |
| Speichern über `onAenderung`, **nicht** beim `laden()` | sonst löste schon das Einlesen beim Start einen Speichervorgang aus — womöglich bevor die Sammlung selbst geladen ist |
| Mehrfaches Hinzufügen: **größere** Anzahl statt Summe | wer eine Karte einmal fürs Set und dreimal fürs Deck braucht, braucht drei, nicht vier |
| Alt-Art hakt den Wunsch nach der Normalversion ab, nicht umgekehrt | fürs Spielen ist das Artwork egal; wer die Alt-Art sucht, will aber die Alt-Art |
| Deck-Wünsche: Normalversion, Anzahl = Bedarf − Besitz | Besitz zählt jedes Artwork (`ownedCount` über die Basisnummer) |
| Teilen im Deckformat `4xOP01-001` | versteht jeder Händler, und der eigene Import liest es wieder ein (Test vorhanden) |

### Eigene Decks (seit v0.12.0)

`my_decks.dart` enthält Modell und Regeln ohne UI, `my_decks_view.dart` die Ansichten. `MeineDecks`
ist wie die Wunschliste ein `ChangeNotifier` mit `onAenderung`, gespeichert in `collection_v2`
unter `myDecks` — damit in Sicherung, Wiederherstellen und Rückgängig enthalten. Die
Sammlungsabdeckung zählt jedes Artwork (`ownedCount` über die Basisnummer), Fehlendes geht als
Normalversion auf die Wunschliste.

**Spielprotokoll (seit v0.22.0).** Liegt im Deck selbst unter `partien`
(`[{at, e: "s"|"n"|"u", g: [Gegner], t: Notiz}]`), damit ohne Zutun in Sicherung und Rückgängig. Ein Kasten
und ein Blatt für beide Editoren; was sich unterscheidet, steht in `ProtokollUmgebung`.

| Entscheidung | Begründung |
| --- | --- |
| Gegner ist freier Text, keine Karten-ID | kein Katalog kennt jedes Deck am Tisch. Gezählt wird nach `falte(name)`, gezeigt die letzte Schreibweise |
| Gegner als Liste | in Commander sitzen mehrere am Tisch, und „Krenko, Mob Boss" enthält selbst ein Komma |
| Leader mit Nummer: „Roronoa Zoro (OP01-001)" | derselbe Name steht auf vielen Leadern, die ganz verschiedene Decks führen |
| Unentschieden zählen nicht in die Quote | so rechnen auch die Ranglisten (`meta_model.dart`), sonst wären die Zahlen nicht vergleichbar |
| Nicht geglättet, dafür immer mit Siegen und Niederlagen | es sind die eigenen Partien, niemand wird gegen andere gereiht |
| Zeitpunkt der Partie ist ihre Kennung | `partieSpeichern` mit demselben Zeitpunkt ersetzt; so kann „Rückgängig" sie genau zurücklegen |

**Die Regeln stammen aus den offiziellen Comprehensive Rules v1.2.1 (28.08.2026)**, nicht aus dem
Gedächtnis:

| Regel | Umsetzung |
| --- | --- |
| 5-1-2: genau 1 Leader, 50 Karten | der Leader steht in `leaderId`, nie in `karten` |
| 5-1-2-1: Character, Event, Stage | anderes → `falscherTyp` |
| 5-1-2-2: nur Farben des Leaders | eine mehrfarbige Karte braucht **alle** ihre Farben im Leader — sonst ist sie zugleich eine Karte einer nicht enthaltenen Farbe |
| 5-1-2-3: höchstens 4 je Kartennummer | gezählt über `baseId`, Alt-Arts zählen mit |
| 5-1-2-4: Karteneffekte gehen vor | „any number of this card in your deck" hebt die Grenze auf (Pacifista OP01-075, Biscuit Warrior OP08-072, Prisoner of Impel Down OP16-042). Leader-Grenzen per Regex aus dem Effekttext: Rayleigh OP12-001 (Kosten ≥ 5), Imu OP13-079 (Events ab Kosten 2), Nami P-117 (nur {East Blue}) |

`LeaderSonderregel.aus` liest nur Sätze mit „Under the rules of this game". Handelt so ein Satz vom
Deckbau (Merkmal: „include", vorsorglich auch „contain" und „any number of"), passt aber auf kein
bekanntes Muster, landet er in `ungeprueft` → die App zeigt *spielbereit\** mit dem Wortlaut statt
eines stillen „spielbereit". Sätze ohne Deckbezug werden übergangen: Brook OP15-022 („you do not
lose when your deck has 0 cards") und Enel OP15-058 („your DON!! deck consists of 6 cards") sind
Spielregeln. In der ersten Fassung lösten beide einen Vorbehalt aus — ein Fehlalarm, gefunden
durch den Katalogtest unten.

**Geprüft gegen die Wirklichkeit** (`test/deck_rules_real_test.dart`): Wer auf einem Turnier
platziert war, hatte ein regelkonformes Deck. Meldet die App dort einen Fehler, ist entweder die
Regel falsch umgesetzt oder die Quelle hat sich verschrieben. Stand 14.11.2026:

| | |
| --- | --- |
| Turnierdecks / davon vollständig im Katalog | 5.043 / 4.918 |
| spielbereit | 4.773 (97,1 %) |
| Anzahl ≠ 50 | 116 — unvollständig abgeschrieben (56× 49, 17× 48, 14× 51 Karten) |
| Farbfehler | 19 — Zahlendreher in der Quelle, z. B. „YP Pudding" mit Leader OP08-098 (Kalgara) statt OP08-058 (Pudding) |
| ohne Leader | 9 — die Leader-Zeile fehlt in der Quelle, die Liste beginnt mit einer Figur |
| Kopienfehler | 6 — dieselbe Nummer zweimal gelistet (`4xEB04-011 4xEB04-011`) |
| Leader-Regel verletzt | 0 — bei 85 Decks mit Rayleigh (26), Imu (51) oder Nami P-117 (8) |

Die Kopienregel fiel zunächst bei 37 Decks durch, bis die Ausnahme „any number of this card"
eingebaut war. Der Test trennt Quell- von Regelfehlern: Er scheitert an jedem Kopienfehler, den
kein doppelter Eintrag in der Quelle erklärt, an jeder verletzten Leader-Regel und an mehr als 1 %
Farbfehlern. Ein zweiter Test verlangt, dass **keine** Deckbau-Regel eines Leaders im Katalog
ungeprüft bleibt — bringt ein neues Set eine neue Formulierung, schlägt er beim nächsten
Katalog-Update an.

**Nicht geprüft:** Sperrlisten — in den Quelldaten stehen sie nicht. Die App sagt das im Editor
dazu. Eine Sperrliste wäre die naheliegende Erweiterung (siehe Abschnitt 9).

### Entfernen, Zurückholen, weitere Exemplare (seit v0.17.0)

Vorher entfernte ein Knopf im Kartenblatt genau ein Exemplar, endgültig und ohne Rückfrage.

| Entscheidung | Begründung |
| --- | --- |
| Verlauf in `collection_v2` unter `deleted`: der Scan mit allen Feldern, dazu Ordnername und Zeitpunkt | steckt damit in Sicherung und Wiederherstellen. Ältere Fassungen überlesen den Schlüssel; kaputte Einträge fallen einzeln heraus und gefährden die Sammlung nicht |
| Der **Ordnername** wird mitgespeichert | der Ordner kann später gelöscht sein. `wiederherstellungsPlan`: gleiche ID → gleicher Name → Ordner neu anlegen → aktiver Ordner |
| Höchstens 10.000 Einträge (bis v0.23: 1.000) | die Einstellungsdatei liegt ganz im Arbeitsspeicher. Mit 1.000 war schon das Löschen eines großen Ordners nicht mehr ganz umkehrbar |
| Zurückgeholte Karten kommen an ihren alten Platz (`nachZeitEinsetzen`) | die Sammlung ist nach Scanzeit geordnet, „zuletzt gescannt" soll stimmen |
| Entfernt wird nach **Identität** der Einträge, nicht nach Karten-ID | sonst träfe „diese zwei" beliebige Exemplare, auch aus anderen Ordnern |
| Auswahl gilt je Ordner-Filter; ein Wechsel leert sie | sonst gingen nach einem Wechsel auf „Alle Ordner" auch Exemplare aus anderen Ordnern mit |
| Leiste „zuletzt gescannt" im Scanner statt eines Dialogs | wer 30 Karten scannt, will nicht 30-mal gefragt werden. Dieselbe Karte erneut zu scannen geht wegen der 5-Sekunden-Sperre nur langsam |
| Plus legt mit `how: 'manual'` an und streicht von der Wunschliste | wie jeder andere Zugang |

### Sprache, Zustand und Tauschliste (seit v0.20.0)

Jedes Exemplar war schon immer ein eigener Eintrag (`StoredScan`). Die Angaben hängen deshalb direkt
daran, als drei freiwillige Felder `spr`, `zst`, `tausch`.

| Entscheidung | Begründung |
| --- | --- |
| Fehlt ein Feld, hat der Nutzer nie etwas angegeben | alte Sammlungen brauchen keine Umwandlung und sehen gespeichert aus wie vorher. „Ohne Angabe" ist etwas anderes als „Englisch". **Zurück auf eine ältere Fassung** heißt aber: Beim ersten Speichern dort fallen die Felder weg |
| Die Codes (`de`, `zhs`, `NM`, …) sind fest | sie stehen in jeder gespeicherten Sammlung und Sicherung |
| Die Tauschliste ist ein Merker am Exemplar, kein Ordner | die Karte bleibt in ihrem Ordner, und zwei von drei Exemplaren lassen sich anbieten |
| „Getauscht" entfernt über denselben Weg wie jedes Entfernen | Verlauf und „Rückgängig" gibt es damit geschenkt |
| Geändert wird nach **Identität** der Einträge (`Map<CollectionEntry, Angaben>`) | wie beim Entfernen: „diese zwei" dürfen keine beliebigen sein |
| Bei verschiedenen Angaben ist im Blatt nichts vorgewählt (`AngabenAenderung`, null = bleibt) | sonst überschriebe „Sprache setzen" für 50 Karten auch deren Zustand |
| Plus übernimmt die Angaben des neuesten gleichen Exemplars, ohne den Tausch-Merker | wer eine deutsche Nami hat und Plus tippt, hat meist noch eine deutsche |
| „Auf Anzahl auffüllen" zählt zuerst genau passende Exemplare, dann die übrigen derselben Karte (`CollectionImport.nochFehlend`) | dieselbe Karte steht jetzt je Sprache und Zustand in einer eigenen Zeile. Vorher prüfte jede Zeile für sich gegen den Bestand und füllte zu wenig auf |

**Sprache lesen (`spiel_matcher.dart`, `MatchResult.sprache`).**
- *Sicher:* das Kürzel hinter dem Set („NEO • DE", „SVI DE 063/198", „42/204 • DE • 1") — nur, wenn es zum
  gewählten Druck gehört —, oder der deutsche Name steht da und der englische nicht. Schlägt die Vorgabe.
- *Unsicher:* Nur der englische Name steht da. Pokémon-Karten heißen auch auf Italienisch und Spanisch oft
  so; das widerlegt nur die Vorgabe „Deutsch".
- `ScanAblauf` sammelt die Sprache über alle Bilder einer Karte: Das winzige Kürzel ist selten auf jedem
  Bild lesbar.
- One Piece, Fusion World: Dort steht kein Kürzel auf der Karte (Abschnitt 6, „Englischen vom japanischen
  Druck unterscheiden"), es gilt die Vorgabe. Final Fantasy: nur über einen deutschen Namen, und den kennt
  der Katalog dort nicht.

**Zustände anderer Apps (`Zustand.ausText`).** Cardmarket hat sieben Stufen, die amerikanische Skala fünf.
„Lightly Played" ist deren zweite Stufe und wird zu **EX**, „Moderately Played" zu GD, „Heavily Played" zu
PL, „Damaged" zu PO. Das Kürzel „LP" allein bleibt Cardmarkets „Light Played": Welche Skala eine fremde
Datei meint, lässt sich daran nicht erkennen.

### Verschieben, Start in der Sammlung, eigene Startseite (seit v0.23.0)

| Entscheidung | Begründung |
| --- | --- |
| Verschoben wird nach **Identität**, geändert wird nur `folderId` (`CollectionEntry.mit`) | Zeitpunkt, Angaben und Platz in der Sammlung bleiben. Die Preiswahl hängt ohnehin an der Karten-ID |
| Erst das Ziel, dann die Anzahl, zuletzt der Name eines neuen Ordners | was schon am Ziel liegt, zählt nicht mit. Und wer abbricht, behält keinen leeren Ordner |
| Die Mengenfrage trennt gleiche Karten nach Ordner, Sprache und Zustand (`_nachExemplaren`) | sonst ginge bei „eine von drei" eine beliebige |
| Ein beim Verschieben angelegter Ordner wird **nicht** aktiv | sonst landeten die nächsten Scans unbemerkt dort. Beim Anlegen über „Ordner" ist es Absicht |
| Start mit Reiter 1, die Reihenfolge der Reiter bleibt | die Kamera geht erst mit „Scannen" an |
| `CollectionView.laedt` zeigt einen Ladekreis | der Katalog von One Piece lädt erst beim Öffnen. Ohne ihn stünde als Erstes „Noch keine Karten" da |
| Reihenfolge und Ausgeblendetes unter `spiele_ordnung_v1`, nur Kennungen | `Spiel.alle` bleibt, wie es ist: Sicherung, Export und Preisalarm gehen weiter über alle Spiele |
| Neue Spiele stehen eingeblendet am Ende, Unbekanntes fällt weg, nie ist alles ausgeblendet | sonst bliebe ein neues Spiel unsichtbar oder die Startseite leer |
| Direktstart nur beim App-Start, und eine angetippte Mitteilung geht vor (`_starten`) | sonst käme man nie auf die Startseite, oder die Mitteilung öffnete das falsche Spiel |

**Blätter und Statusleiste:** Jedes `showModalBottomSheet` mit `isScrollControlled` braucht auch
`useSafeArea: true`. Sonst wächst ein langes Blatt bis unter Uhr und Akkuanzeige, und Knöpfe ganz oben sind
schlecht zu treffen (im Emulator am Kartenblatt gefunden, seit v0.23.0 überall gesetzt).

Die eigene Reihenfolge steckt **nicht** in der Sicherung, denn die gilt je Spiel. Nach einer Neuinstallation
sind alle Spiele wieder da.

### Kopieren, Decks, große Sammlungen (seit v0.24.0)

**Karten in mehreren Ordnern.** Beim Kopieren fragt die App, ob die Karte nur einmal zählt.

| Entscheidung | Begründung |
| --- | --- |
| „Nur einmal zählen": **ein** Eintrag, weitere Ordner stehen in `auchIn` | Zwei verknüpfte Einträge hätten jede Summe im Programm zu einem Sonderfall gemacht (Anzahl, Wert, Set-Fortschritt, Decks, Export). So stimmt alles von selbst |
| „Als weitere Karte zählen": ein neuer Eintrag mit eigenem Zeitpunkt | es ist ein eigenes Exemplar, wie gescannt |
| Ob eine Karte in einem Ordner liegt, sagt `liegtIn`, nie `folderId` allein | sonst fehlt die Karte in ihrem zweiten Ordner |
| Aus einem Ordner entfernen oder den Ordner löschen nimmt nur diesen Ordner weg, solange ein anderer bleibt | erst ohne Ordner ist die Karte wirklich weg und steht unter „Gelöschte Karten" |
| Ältere Fassungen überlesen `auchIn` | die Karte liegt dort nur in ihrem Hauptordner, verloren geht sie nicht |
| Spalte „Auch in" in der Excel-Tabelle | sonst wäre die Verknüpfung nach dem Wiedereinlesen weg |

**Decks.** `MeineDecks.uebertragen` kopiert oder verschiebt, `duplizieren` legt eine Kopie ohne Spielprotokoll an. Das
Markieren steckt als Mixin `DeckAuswahl` in beiden Editoren. Regeln sperren nichts, sie stehen nur dabei: Wer
umbaut, hat zwischendurch immer ein unfertiges Deck. Ein neues Deck entsteht erst, wenn die Menge bestätigt ist.

**Ohne Obergrenze.** Die Sammlung hatte nie eine Grenze, wohl aber der Import: Abbruch ab 5.000 Karten, 99 je
Zeile. Jetzt gelten 10.000 je Zeile (`CollectionImport.maxProZeile`), allein gegen Tippfehler. Ab 100 Stück
nennt die Vorschau die Zeile.

Damit das flüssig bleibt, gemessen auf dem PC mit 20.000 Karten:

| Stelle | vorher | jetzt |
| --- | --- | --- |
| „Alle" markieren | 4.977 ms | 117 ms |
| 1.000 verknüpfte Karten ersetzen | 297 ms | 16 ms |

- `StoredScan` und `GeloeschteKarte` merken sich ihren fertigen JSON-Text. Beim Speichern wird nur neu
  geschrieben, was sich geändert hat.
- Lesen und Schreiben großer Stände läuft neben der Oberfläche (`CollectionStore.imHintergrund`, ab 300.000
  Zeichen).
- **Nie** in einer Schleife über die Sammlung `indexOf`, `contains` oder `==` auf Listen benutzen. Dafür gibt es
  `Set<CollectionEntry>.identity()`. `grosse_sammlung_test.dart` hält die Zeiten fest.

**Update-Hinweis.** `AppUpdate` sieht bei jedem Öffnen nach. Das Blatt geht von selbst auf, wenn die Antwort binnen
10 Sekunden da ist, nichts anderes offen ist und nicht gescannt wird, und höchstens einmal je Start. Sonst
bleibt der Streifen. Kommt die App aus dem Hintergrund zurück, sieht sie höchstens alle 24 Stunden nach und
zeigt nur den Streifen.

### Automatische Sicherung (seit v0.21.0)

Dateien statt Konto: Der Nutzer wählt einen Ordner, die App legt dort je Spiel eine Sicherung ab. Der Inhalt
ist derselbe wie bei der Sicherung von Hand (`CollectionExport.buildBackupJson`), sie lässt sich also auch
über „Liste einlesen" öffnen.

| Entscheidung | Begründung |
| --- | --- |
| Storage Access Framework (`ACTION_OPEN_DOCUMENT_TREE` mit dauerhaftem Recht) | der einzige Weg, der ohne Speicherberechtigung eine Deinstallation übersteht. MediaStore scheidet aus: Nach einer Neuinstallation darf die App ihre eigenen alten Dateien dort nicht mehr lesen |
| Gesichert wird bei `AppLifecycleListener.onHide`, beim Start und nach dem Verlassen eines Spiels, nur bei geänderter Prüfsumme | ein Hintergrundauftrag wäre nutzlos: Ohne die App ändert sich nichts. Die Prüfsumme gilt dem gespeicherten Rohtext |
| Jede Sicherung ist eine **neue** Datei, danach wird aufgeräumt | Überschreiben ließe bei einem Abbruch eine halbe Datei zurück. Eine zu kurz geschriebene Datei löscht `SicherungChannel` sofort |
| Es bleibt je Spiel die neueste Datei der letzten 7 Tage *mit Sicherung* und die neueste der letzten 12 Monate *mit Sicherung* | Kalendertage würden bei einer langen Pause alles löschen |
| Gelöscht wird nur, was diese Installation selbst geschrieben hat (`_eigene`) | im selben Ordner liegen nach einer Neuinstallation die alten Dateien, oder ein zweites Handy schreibt mit |
| Leere und unlesbare Sammlungen werden nicht gesichert (`hatInhalt`) | sonst verdrängte eine beschädigte Sammlung nach und nach die guten Dateien |
| Beim Start wird nachgesehen, ob die eigenen Dateien noch da sind (`pruefen`) | wer den Ordner leert, bekommt sonst erst nach der nächsten Änderung wieder eine Sicherung und merkt es nicht |
| Zurückholen geht über `CollectionStore.importRaw` | damit gibt es „Rückgängig" unter „Liste einlesen" geschenkt. Ein offenes Spiel liest danach neu (`onZurueckgeholt`), sonst schriebe es den alten Stand zurück |
| Dateiname `<spiel>-autosicherung-<Tag>_<Uhrzeit>.json` | Spiel und Zeit stehen im Namen, die Liste braucht keine Datei zu öffnen. `Spiel.dateiName` und das Muster **nicht ändern** |

Grenzen: Android sperrt die oberste Speicherebene und „Download" für die Ordnerwahl (Unterordner gehen).
Versionswahl und Zielpreise stecken in der Sicherung, die Einstellungen des Preisalarms nicht.

### Meta: Ranglisten aus zwei Quellen (seit v0.17.0)

Gewünscht waren drei Seiten: EGMAN, OPlayTCG und TCG Matchmaking. Alle drei weisen automatische
Abrufe ab (Abschnitt 6). Sie stehen deshalb in der Quellenwahl als Links, die sich im Browser-Tab
öffnen (`metaSeiten`). Was die App selbst zeigt, stammt aus zwei offenen Quellen:

| | Limitless | onepiecetopdecks |
| --- | --- | --- |
| Datei | `docs/data/meta.json` | `docs/data/decks.json`, Schlüssel `ranglisten` |
| Grundlage | Online-Turniere ab 16 Spielern, **jede Partie** | Turniere vor Ort, **nur gute Plätze**, mit Decklisten |
| Rang nach | geglätteter Siegquote | Punkten je Platz × Turniergröße |
| Stufen S/A/B/C, sonst D | ab 54 / 51,5 / 49 / 46,5 % | ab 10 / 5 / 2,5 / 1 % aller Punkte |

- **Siegquote geglättet:** 60 gedachte ausgeglichene Partien zählen mit. Sonst stünde 3:0 vor
  300:200. Unter 30 Partien gibt es keinen Rang. Angezeigt wird die echte Quote; deshalb kann
  55,6 % aus 392 Partien vor 55,8 % aus 217 stehen.
- **Spiegelduelle, Freilose und Unentschieden zählen nicht.** Ein Spiegelduell steht immer 1:1 und
  zöge das meistgespielte Deck zur Mitte.
- **Aus Platzierungen keine Siegquote:** Die Verlierer veröffentlicht niemand, sie wäre erfunden.
- **Die Stufen legt diese App fest.** Sie sind nicht die der Seiten — das sagt auch der ⓘ-Dialog.
- **`docs/data/limitless-archiv.json`** hält jedes Turnier einmal, verdichtet und ohne
  Spielernamen. Beendete Turniere ändern sich nicht, also holt der tägliche Lauf nur neue. Limit:
  50 Anfragen in 5 Minuten, das Skript liest die Kopfzeile `RateLimit`.
- **Decklisten** kommen immer von onepiecetopdecks; Limitless liefert für diese Turniere keine. Fehlt
  zu einem Leader eine Liste aus dem Set, gelten die aus dem neuesten Set, in dem er vorkommt
  („Liste aus OP17").

**Ordnen (`meta_ordnung.dart`).** Voreingestellt steht das Beste oben, unabhängig vom Besitz.
„Karten vorhanden, dann Rangliste" ordnet nach **Besitzstufen** (komplett, ab 80 %, ab 50 %, ab 25 %,
darunter): Nach dem genauen Prozentwert hätte fast jedes Deck seinen eigenen Platz, und der Rang käme
nie zum Zug. Der angezeigte Platz ist immer der aus der ganzen Rangliste, auch bei Filtern.

**Neue Leader** kennt der eingebackene Katalog erst mit dem nächsten App-Update. Sie bleiben in der
Rangliste (Name aus der Quelle, ohne Bild): `keineLeader` schließt nur Nummern aus, die der Katalog
nachweislich als Nicht-Leader führt.

**Zwei Sets auf einer Seite.** onepiecetopdecks fasst EB05 und OP18 auf einer Seite zusammen
(„eb05op18"). Bis v0.16 fand das Skript dort kein Set, und die neuesten Decks standen unter „?".
`teileSets` trennt jetzt am ersten Tag, an dem Karten des neuen Sets gespielt wurden.

### Mehrere Kartenspiele (seit v0.18.0)

Beim Start wählt man das Spiel: One Piece, Magic, Pokémon, Lorcana, Dragon Ball (Fusion World) oder seit
v0.19.0 Final Fantasy. Dahinter liegt sechsmal dieselbe App, jede mit eigener Sammlung, eigenen Ordnern, Decks, Wünschen und
eigenem Preisalarm. Alles, worin sich die Spiele unterscheiden, steht in `spiel.dart` (`Spiel`).

| Entscheidung | Begründung |
| --- | --- |
| Das Spiel wird **durchgereicht**, nie global gemerkt | sonst könnte ein noch laufender Speichervorgang von Magic in der Pokémon-Sammlung landen |
| Speicherschlüssel `collection_v2` + `_mtg`, `_pkm`, `_lor`, `_fw`, `_ff`; One Piece **ohne** Anhang | die bestehende Sammlung bleibt liegen, wo sie seit der ersten Version liegt. Kein Umzug, also auch kein Umzugsfehler |
| Sicherungen nennen ihr Spiel (`"spiel": "mtg"`); ohne Angabe gilt One Piece | `importRaw` lehnt die Sicherung eines fremden Spiels ab |
| Kennungen `op`, `mtg`, `pkm`, `lor`, `fw`, `ff` **nie ändern** | sie stecken in Schlüsseln, Ordnern, Adressen und in der Kotlin-Prüfung |
| Name auf dem Handy „TCG Scanner"; Paket-ID, APK-Name und Repository bleiben | mit einer anderen Paket-ID wäre es für Android eine neue App: kein Update, leere Sammlung |
| Mitteilungen: Nummern 4201 (One Piece) und 4211 bis 4215 | sonst überschriebe der Alarm des einen Spiels den des anderen |

**Zwei Arten von Spielen (`vieleAusgaben`).** Bei One Piece und Fusion World steht auf jedem Nachdruck
dieselbe Nummer. Bei Magic, Pokémon, Lorcana und Final Fantasy hat jeder Druck eine eigene. Dort gibt es deshalb zwei
Ebenen: die **Spielkarte** (`SpielKarte`: Name, Regeln, Formate) und ihre **Drucke** (`DruckKarte`: Set,
Nummer, Bild, Preis). Die Sammlung speichert Drucke. Decks, Besitz und Regeln zählen Spielkarten — ein
Sol Ring aus jeder Ausgabe erfüllt den Platz im Deck. Foil und Reverse Holo sind ein eigener Druck mit
der Endung `-FOIL`; Drucke, die es nur als Foil gibt, tragen keine Endung.

#### Datenlauf und Branch `daten`

`scripts/spiele/lauf.js` baut alles, der Workflow `update-spiele.yml` startet ihn täglich um 05:17 UTC
und legt das Ergebnis in den Branch **`daten`**. Der besteht immer aus **einem einzigen Commit** und wird
jedes Mal ersetzt: Die gepackten Dateien ändern sich täglich komplett, im Hauptzweig wüchse das
Repository um einige Megabyte am Tag. Der Preisverlauf steckt in den Dateien selbst, nicht in der
Git-Historie — anders als bei One Piece.

| Datei je Spiel | Inhalt |
| --- | --- |
| `katalog.json.gz` | Sets, Spielkarten (`gruppen`) und Drucke (`karten`) |
| `preise.json.gz` | `{asOf, prices: {ID: Euro}}` — die einzige Datei, die sich an einem gewöhnlichen Tag ändert |
| `versionen.json.gz` | nur Fusion World, Format wie `versions.json` |
| `meta.json.gz` | Ranglisten je Format und Decklisten |
| `precons.json.gz` | nur Magic |
| `verlauf/set-<SET>.json` | Preisverlauf je Set in Cent. Magic erst ab 50, Pokémon ab 20 Cent |
| `archiv.json.gz`, `precons-archiv.json.gz` | nur für den nächsten Lauf; die App lädt sie nicht |

`index.json` nennt je Datei Größe und Prüfsumme. Die App (`SpielLager`) lädt beim ersten Öffnen eines
Spiels alles (Magic 4,7 MB, die anderen unter 0,5 MB), danach nur, was sich geändert hat. Ohne Netz
gilt der letzte Stand.

> **Das Format unter diesen Adressen bleibt für immer Version 1.** Installierte Apps lesen es. Felder
> dürfen dazukommen; wer etwas umbaut, braucht einen neuen Pfad.

Aufbau des Katalogs — Listen statt Objekte, das halbiert die Größe:

| Liste | Felder der Reihe nach |
| --- | --- |
| `sets[i]` | Code, Name, Datum, Größe des Grundsets (0 = unbekannt), aufgedrucktes Kürzel, Cardmarket-Ausgabe |
| `gruppen[i]` | Name, deutscher Name (0 = gleich), Typ, Farben, Farbidentität, Kosten (Pokémon: KP), Format-Bits, Merkmale, Höchstzahl, bei Fusion World und Final Fantasy noch Nummer und Kampfkraft |
| `karten[SET][j]` | Nummer, Spielkarte, Seltenheit, Bild, Fassungen (1 normal, 2 Foil), Produktnummer, Produktnummer Foil, Cardmarket-Pfad, kleines Bild, Motivname |

Fällt eine Quelle aus, bleibt ihr alter Stand stehen, der Rest wird veröffentlicht und der Lauf endet
rot; am Ende des Protokolls steht unter „Ausgefallen", was fehlte und warum (`G.ausfall`). Zu wenige
Karten (`MINDESTENS`) gelten als Ausfall. Fehlt nur die Datei mit den deutschen Namen, gelten die
bisherigen weiter.

```bash
npm run data:spiele                                              # alles, nach data/spiele
node scripts/spiele/lauf.js --ziel <ordner> --vorher <alter Stand> --spiele pkm --ohne-meta
gh workflow run update-spiele.yml                                # auf GitHub
gh workflow run update-spiele.yml -f spiele=lor                  # nur Lorcana
```

MTGTop8 bittet um 5 Sekunden Abstand. Mit höchstens 260 Abrufen je Lauf sind das bis zu 25 Minuten;
Decklisten ändern sich nicht und werden nur einmal geholt, spätere Läufe sind deshalb kürzer.

#### Woher die Daten stammen

| Spiel | Karten | Preise | Ranglisten in der App | Nur als Link |
| --- | --- | --- | --- | --- |
| Magic | Scryfall (Massendatei), deutsche Namen und Größe der Grundsets seit 2023 von MTGJSON | Cardmarket | Commander: Playgroup.gg. Alle anderen Formate: MTGTop8 | EDHREC, MTGGoldfish, EDHTop16, Precon-Rangliste von Playgroup |
| Pokémon | TCGdex | Cardmarket | Limitless | Limitless (offizielle Turniere), pokemon.com |
| Lorcana | LorcanaJSON | Cardmarket | Limitless, **Stand November 2025** | inkDecks, Lorcana.gg, Geeky Domain, Spellmana |
| Fusion World | TCGCSV | Cardmarket | keine freie Quelle | Geeky Domain, Spellmana, dragonball.gg, Limitless, Bandai |
| Final Fantasy | TCGCSV | Cardmarket | keine freie Quelle | FFDecks, Materia Hunter, Square Enix |

Bei Magic, Pokémon und Lorcana nennt die Kartenquelle Cardmarkets Produktnummer selbst — das Raten
aus Abschnitt 5 entfällt. Bei **Fusion World** nicht: Gepaart wird nur, wo es aufgeht (gleiche Ausgabe,
gleich viele Fassungen, dann nach Preisrang). Sonst bekommt nur die Grundfassung einen Preis, und der
Nutzer wählt seine Version wie bei One Piece.

**Final Fantasy** (`finalfantasy.js`) paart genauso, hat aber eigene Fallen:

| Befund | Umgang damit |
| --- | --- |
| Nachdrucke tragen zwei Nummern: „Re-137C/16-099C" — vorn der Druck, hinten die Karte | Druck-ID ist die vordere (`RE-137`), Spielkarte und Deckregel gehen nach der hinteren. Cardmarket nennt fast immer die hintere |
| Full Art und normale Karte tragen dieselbe Nummer | zwei Fassungen (`-ALT`), gepaart nach Preis: Die teurere ist die Full Art |
| Karten aus Starter-Decks sind bei TCGplayer ein eigenes Produkt, ihr Foil liegt im Booster | ein Druck mit beiden Fassungen. „Deck Exclusive" bleibt getrennt, dort ist das Bild zum Teil ein anderes (3-133 Quina) |
| Bei jungen Sets steht der Trend auf 2 Cent, das günstigste Angebot auf 10 € | `preisVon`: Liegt der Trend unter der Hälfte des günstigsten Angebots, gilt der Durchschnitt, sonst das Angebot |
| 272 von 5.692 Drucken ohne Cardmarket-Produkt | Boss Decks, Kristall-Marker, Deck Exclusive und mehrdeutige Nachdrucke. Geraten wird nicht |

#### Ranglisten

Drei Arten, weil die Quellen Verschiedenes hergeben. Die App sagt jeweils dazu, welche sie zeigt:

| Art | Grundlage | Rang nach |
| --- | --- | --- |
| `commander` | private Runden auf Playgroup.gg, 1,3 Mio. Partien | geglätteter Siegquote (100 gedachte durchschnittliche Partien zählen mit). Stufen ab 42 / 37 / 32,5 / 28 % |
| `anteil` | vorn platzierte Decks bei MTGTop8 | Anteil am Format, Stufen ab 10 / 5 / 2,5 / 1 %. **Keine Siegquote:** Verlierer stehen dort nicht |
| `quote` | alle Partien der Limitless-Turniere | geglätteter Siegquote, Rechnung wie bei One Piece (`meta.js`) |

- **Commander-Durchschnitt 33,5 % statt 25 %:** Viele Runden haben nur drei Spieler. Deshalb eigene Stufen.
- **Voreinstellung „ab 500 Partien"**, sonst stünden oben Commander, die kaum jemand spielt.
- **cEDH und Commander sind zwei Listen.** Commander sind private Runden, cEDH sind Turniere.
- **MTGTop8 zeigt für Duel Commander unter „2 Months" die cEDH-Zahlen.** `istKopie`
  erkennt das (gesehen am 26.12.2026); die App zeigt dort nur zwei Wochen und große Turniere.
- **Precons:** Eine freie Rangliste gibt es nicht. Neben dem Precon steht die Siegquote seines
  **Commanders** aus allen Decks mit ihm, mit genau diesem Hinweis.

#### Erkennung

`SpielMatcher` implementiert dieselbe Schnittstelle wie `CardMatcher`. Was auf der Karte steht, ist je
Spiel verschieden:

| Spiel | Aufdruck | Eindeutig? |
| --- | --- | --- |
| Magic | Name oben; seit 2014 unten links „R 0266 / NEO • EN" | Name immer, Ausgabe nur mit der kleinen Zeile. Vorher helfen „123/249" und das Copyright-Jahr |
| Pokémon | „080/198", seit Karmesin & Purpur mit Setkürzel | mit dem Namen zusammen; von 21.439 Karten bleiben 98 mehrdeutig |
| Lorcana | „102/204 • EN • 7" | ja |
| Fusion World | „FB01-001" | ja, das Motiv nicht |
| Final Fantasy | „1-182L", Nachdrucke „Re-137C/16-099C", Promos „PR-012/3-045H" | ja, Full Art nicht |

Treffer tragen **Punkte** und das Merkmal `sicher`. Sichere brauchen zwei übereinstimmende Bilder,
unsichere vier (`ScanAblauf.lesungenUnsicher`). Über alle Bilder hinweg gewinnt der Treffer mit den meisten
Punkten — liest die Kamera die kleine Zeile nur einmal scharf, zählt dieses Bild. War die Ausgabe
unsicher, sagt die Leiste „zuletzt gescannt" das und führt zu **Andere Ausgabe wählen**.

**Foil und Reverse Holo erkennt die Kamera nicht**, dafür ist der Schalter im Scanner da.

**Gemessen** an nachgebildeten Texten aus dem echten Katalog (`spiel_echt_test.dart`), nicht an Fotos:
Pokémon mit Nummer und Name 99,9 %, deutsche Namen, Lorcana, Fusion World und Final Fantasy 100 %. Wie gut die Kamera
die winzige Magic-Zeile liest, zeigt erst das Gerät.

#### Regeln beim Deckbau

`DeckFormat` und `SpielPruefung` in `spiel_decks.dart`. Die Bannlisten stecken als Format-Bits im Katalog
und kommen damit täglich neu — anders als bei One Piece.

| Spiel | Geprüft |
| --- | --- |
| Magic | Commander: 100 Karten, jede einmal, Farbidentität, Partner und Hintergrund, Bannliste. Sonst ab 60 Karten, höchstens 4, Bannliste, in Vintage auch die beschränkten Karten. Kein Sideboard |
| Pokémon | genau 60, höchstens 4 gleichen Namens, mindestens ein Basis-Pokémon, eine ASS-KLASSE, ein Strahlendes |
| Lorcana | ab 60, höchstens 4, höchstens zwei Tinten |
| Fusion World | 1 Leader, genau 50, höchstens 4 je Nummer, Farben des Leaders. Keine Sperrliste |
| Final Fantasy | genau 50, höchstens 3 je Nummer (Nachdrucke zählen zusammen), dazu bis zu 8 Limit-Break-Karten extra. Quelle: Tournament Rules 2.1, Abschnitt 6-1. Die Sperrliste ist nur verlinkt |

**Gegenprobe an echten Decks** (26.12.2026): 183 von 186 Commander-Precons gelten als spielbar. Zwei
enthalten eine heute gebannte Karte, in einem steht eine Karte doppelt. Bei Pokémon
sind es 172 von 175 Turnierdecks.

#### Tests mit echten Daten

`spiel_echt_test.dart` läuft nur, wenn `SPIEL_DATEN` auf einen Ordner mit `<spiel>/*.json.gz` zeigt:

```powershell
git clone --depth 1 --branch daten https://github.com/FeyzAras/onepiece-scanner.git <ordner>
$env:SPIEL_DATEN = '<ordner>'; flutter test test/spiel_echt_test.dart
```

**Ein weiteres Spiel aufnehmen:** `Spiel` in `spiel.dart`, Regeln in `spiel_decks.dart`, ein Zweig in
`SpielMatcher.match`, Datenmodul in `scripts/spiele/`, Eintrag in `PreisAlarmSpiele.kt`. Der Test
`spiel_katalog_test.dart` vergleicht Dart und Kotlin. Dazu ein Logo unter `assets/logos/<id>.png` und ein
Musterkatalog in `test/hilfe/spiel_muster.dart`.

#### Logos (seit v0.19.0)

Die Startseite zeigt auf Wunsch des Nutzers die Original-Logos. Fünf stehen auf heller Platte, das von
Fusion World auf dunkler (`logoAufDunkel`), weil sein Schriftzug weiß ist. Fehlt eine Datei, erscheint
`Spiel.zeichen`.

> **Die Logos sind Marken der Hersteller, und Repository wie APK sind öffentlich.** Wizards untersagt die
> Nutzung seiner Logos in der Fan Content Policy ausdrücklich, Pokémon lehnt sie laut Nutzungsbedingungen
> ab; bei Ravensburger fand sich keine Regel für Fans, Bandai und Square Enix sind nicht geprüft. Verlangt
> jemand die Entfernung: Datei aus `assets/logos` löschen und die Prüfung in `spiel_katalog_test.dart`
> anpassen, dann steht dort wieder das Symbol.

### Reiter „Karten" (seit v0.15.0)

Der ganze Katalog zum Durchsuchen, nach dem Vorbild der Cardmarket-Suche. `karten_katalog.dart`
rechnet (ohne UI), `karten_view.dart` zeigt, `karten_details.dart` ist das Detailblatt, das auch
die Seite „Preisänderungen" benutzt.

| Entscheidung | Begründung |
| --- | --- |
| Set-Zugehörigkeit: `setCode` **oder** `produktSets` (`KartenKatalog.imSet`) | SP-Karten wie die OP17-040 aus dem OP-18-Display tragen eine fremde Nummer. „op18" muss sie finden — die Suche der Sammlung kennt `produktSets` seitdem auch |
| Ohne Preis immer ans Ende, in beiden Richtungen | sonst stünden bei „Preis aufsteigend" die Motive ohne eigenes Cardmarket-Produkt ganz oben |
| Gleicher Name: Nummernfolge auch bei „Z–A" | nur die Namen kehren sich um; die Zoros bleiben in Albumreihenfolge |
| Seltenheit: TR, SP, SEC, SR, L, R, UC, C, Promos zuletzt | die Seltenheit einer Promo sagt nichts über den Wert |
| `KartenUmgebung` als ein Objekt | Details brauchen Preis, Versionen, Besitz, Verlauf, Wunschliste, Set-Namen und „hinzufügen" — einzeln durchgereicht würde jede neue Aufrufstelle zur Parameterlawine |
| Trefferliste mit Signatur zwischengespeichert (`u.stand` = `_datenStand` in main.dart) | neu gerechnet wird nur, wenn sich Filter, Sortierung, Sammlung, Preise, Versionen oder Versionswahl ändern — nicht bei jedem `setState` der App |
| Knopfreihen umbrechen (`Wrap`) statt seitlich scrollen | bei 360 dp Breite lagen „Filter" und „Spanne" außerhalb des Bildes; gefunden von den Widget-Tests |

### Export (seit v0.15.0)

`collection_export.dart` baut die vier Formate, `export_blatt.dart` ist das Blatt,
`datei_ablage.dart` + `DateiChannel.kt` legen die Datei ab.

| Entscheidung | Begründung |
| --- | --- |
| Cardmarket-CSV im Format von TCGPowerTools: Komma, Dezimalpunkt, UTF-8 ohne BOM, Spalten `cardmarketId, quantity, name, set, cn, condition, language, price, comment` | Cardmarket selbst nimmt von privaten Konten keine Datei an (Abschnitt 6); TCGPowerTools ist der Weg dorthin |
| Eine Zeile je Produktnummer, Sprache und Zustand | zwei gleiche Exemplare derselben Version sind `quantity 2`; dieselbe Nummer in zwei Versionen sind zwei Zeilen. Ohne Produktnummer: eine Zeile je Karte mit leerer `cardmarketId` |
| `language` = Angabe des Nutzers, sonst English; bei `jpOnly` und „(Non-English)"-Ausgaben Japanese, wenn nichts oder „Englisch" angegeben ist | sonst ginge ein japanischer Druck als englischer ins Angebot |
| `condition` = Angabe des Nutzers, sonst NM | die Werte MT, NM, EX, GD, LP, PL, PO und die ausgeschriebenen Sprachen („German", „Simplified Chinese") stehen so in der [TCGPowerTools-Anleitung von neosatoshi](https://neosatoshi.com/de/guides/tcgpowertools-guide). **Aus zweiter Hand:** Eine Beschreibung von TCGPowerTools selbst war am 2026-12-27 nicht erreichbar, ein echter Upload ist nicht ausprobiert |
| `set` = Ausgabe ohne „· Nr. N", leer bei „Sonderausgabe", „Promo-Sammlung", „Cardmarket-Ausgabe" | das sind Namen der App, nicht Cardmarkets |
| Wunschliste als Text `4x Name NUMMER`, Klammern im Namen durch Leerzeichen ersetzt | Cardmarkets „Wants" lesen Klammern als Versionsangabe |
| Die eigene Cardmarket-CSV wird wieder eingelesen | `cardmarketId` → `findeProdukt` → Motiv; ist es nicht die automatische Version, wird sie als Versionswahl übernommen. Rundlauf-Test in `export_cardmarket_test.dart` |
| Speichern über MediaStore in „Download" (ab Android 10) | braucht keine Speicherberechtigung; Android 9: Hinweis und Teilen-Dialog |
| BOM nur in der Excel-Tabelle | Excel braucht ihn für Umlaute, TCGPowerTools nicht |
| Nach Seltenheit geordnet, die seltenste zuerst, darin nach Set und Nummer (seit v0.24.0, umstellbar auf Set) | Nutzerwunsch. Die Rangfolge je Spiel gibt es schon: `KartenKatalog.seltenheitsRang`, `Spiel.seltenheitsRang` |
| Überschriften der Excel-Tabelle in Zeile 1, der Preisstand als Spalte (seit v0.24.0) | vorher stand eine Hinweiszeile darüber, und Excels Filter griff nicht. Der Import liest beide Formen |
| Sicherung immer vollständig, Ordnerwahl dafür gesperrt | eine Teilsicherung, die wie eine ganze aussieht, war schon einmal ein stiller Datenverlust (Abschnitt 7) |

### Preisänderungen und Preisalarm (seit v0.15.0)

**In der App** rechnet `PreisAenderungen.berechnen` aus den Verlaufsdateien je Set (siehe
„Der Preisverlauf"):

- „Heute" ist der neueste Tag über alle geladenen Verläufe. Ein Set, dessen Verlauf nicht bis
  heute reicht, zählt als *ohne Vergleich* — sonst verglichen sich veraltete Preise.
- Der Vorher-Preis ist der letzte bekannte am oder vor dem Vergleichstag, **nie vor
  `kPreiseVerlaesslichAb` (24.11.2026)**: Davor stehen die falschen japanischen Preise
  (Abschnitt 5). Der 30-Tage-Vergleich wird deshalb vorerst gekappt, die Seite sagt das.
- Karten mit eigener Versionswahl fehlen — der Verlauf gilt für die automatische Version
  (bekannte Grenze, siehe oben). Die Seite nennt ihre Zahl.

**Im Hintergrund** prüft ein nativer WorkManager-Auftrag, ohne die Flutter-Seite zu starten.
App und Prüfung sprechen über Dateien in `filesDir/preisalarm/`:

```
App (Dart, preis_alarm.dart)          Datei              PreisAlarmWorker (Kotlin)
beobachtungSchreiben()  ──────────►  beobachtung.json  ──►  Einstellungen + Karten, jeder Lauf
standSchreiben() beim Einschalten ─►  stand.json      ◄──►  Vergleichspreise je Karte
meldungen()  ◄─────────────────────  meldungen.json   ◄──   neueste zuerst, höchstens 100
gesehenSetzen()  ─────────────────►  gesehen.json            (nur die App: „n neu")
```

| Entscheidung | Begründung |
| --- | --- |
| androidx WorkManager direkt, alle 6 h, nur mit Netz, `KEEP` | ein Flutter-Hintergrund-Plugin müsste die Dart-Engine im Hintergrund hochfahren — für einen HTTP-Abruf und einen Vergleich. Preise ändern sich einmal am Tag, 6 h genügen |
| Rechnung in `PreisAlarmLogik.kt` ohne Android-Klassen | als JVM-Test prüfbar. Auf dem Handy fiele ein Fehler nie auf — es käme einfach keine Mitteilung |
| **Vergleichspreis je Karte statt Vortag** | Cardmarkets Trend steigt meist über mehrere Tage (0,20 → 0,60 → 1,10 → 1,40 €). Ein Tagesvergleich hätte bei 1 € Schwelle nie gemeldet — so war die erste Fassung, vor dem Release umgebaut. Vergleichspreis: beim Einschalten der aktuelle, nach einer Meldung der gemeldete. Werden nur Anstiege gemeldet, folgt er fallenden Preisen nach unten (gemessen wird vom Tief); mit Rückgängen bleibt er bis zur Meldung stehen |
| Versionswahl (`wahl`) im Stand | wechselt der Nutzer die Version (0,20 € → 74 €), ist das kein Marktsprung: neuer Vergleichspreis, keine Meldung |
| Kennung `basis` aus Karten und Wahl | ändert sich die Sammlung, wird die Preisliste auch ohne neuen Preisstand gelesen, damit neue Karten ihren ersten Vergleichspreis bekommen. Sonst `If-None-Match` → 304 |
| Preis wie in der App: gewählte Version aus `versions.json`, sonst Tagespreis | sonst meldete der Alarm Beträge, die die App nirgends zeigt |
| Beim Einschalten schreibt die App den Stand | sonst enthielte die erste Meldung alles, was sich bewegt hat, während der Alarm aus war |
| Antippen öffnet die Seite über das Intent-Extra `ziel=preisaenderungen` | `MainActivity` merkt es sich beim Kaltstart (`startZiel`) oder meldet es per `onNewIntent`; die App öffnet die Seite erst, wenn die Sammlung geladen ist |
| `POST_NOTIFICATIONS` erst beim Einschalten erfragt | nicht beim App-Start — wer den Alarm nie nutzt, wird nie gefragt |

**Zielpreis je Karte (seit v0.21.0).** Liegt in `collection_v2` unter `ziele` (`{id: {u, o, ab}}`, Cent:
höchstens, mindestens, Preis beim Setzen) und geht mit der Karte als `ziel` in `beobachtung.json`.

| Entscheidung | Begründung |
| --- | --- |
| Gemeldet wird der **Schritt über die Grenze**, nicht der Zustand | sonst käme alle 6 Stunden dieselbe Mitteilung. Der Stand merkt sich je Karte Kennung, Lage und Preis (`ziele: {id: {k, l, p}}`) |
| `ab` = Preis beim Setzen | ist das Ziel da schon erreicht, weiß es der Nutzer; das Blatt sagt es ihm sofort. Eine andere Cardmarket-Version setzt `ab` neu (`neuerBezug`) |
| Zielpreise gelten auch bei ausgeschaltetem Preisalarm und für Karten außerhalb der Sammlung (`anzahl: 0`) | auf der Wunschliste stehen gerade die Karten, die man nicht hat. `PreisAlarmLogik.aktiv` entscheidet, ob ein Spiel geprüft wird; mit ausgeschaltetem Alarm nur seine Zielkarten |
| Eine Karte kann beides auslösen, gemeldet wird sie dann einmal, als Zielpreis | das ist die genauere Nachricht |
| Die Seite „Preisänderungen" weist auf fehlende Erlaubnis hin | nach einer Neuinstallation bringt die Sicherung die Zielpreise zurück, die Erlaubnis für Mitteilungen aber nicht |

**Im Emulator prüfen:** `adb root`, in `files/preisalarm[/<spiel>]/beobachtung.json` `u` und `ab` so
setzen, dass der heutige Preis dazwischen liegt, die Uhr um 7 Stunden vorstellen (WorkManager weist sonst auch
einen erzwungenen Lauf ab) und die Auftragsnummer aus `dumpsys jobscheduler` starten: `cmd jobscheduler run
-f -n androidx.work.systemjobscheduler de.feyzaras.onepiece_scanner <Nr>`.

**Nur am Gerät prüfbar:** ob WorkManager im Energiesparmodus des Handys verlässlich läuft.

### Angebote auf Cardmarket (seit v0.16.0, Produktseite seit v0.16.1)

Nutzerwunsch: zu einer Karte alle Angebote sehen wie bei Cardmarket, nur von Verkäufern aus
Deutschland. Eine eigene Liste in der App geht nicht — Einzelangebote und Verkäuferland gibt es
nur über die geschlossene API oder die Website (Abschnitt 6). Deshalb öffnet der Knopf
**Angebote aus Deutschland** in den Kartendetails Cardmarkets eigene Produktseite, Filter gesetzt.
Drei Ziele, in dieser Reihenfolge:

```
…/de/OnePiece/Products/Singles/<Ausgabe>/<Karte>[-V<n>]?sellerCountry=7   Produktseite der Version
…/de/OnePiece/Cards/<Karte>/Versions                                     Seite nicht sicher bekannt
…/de/OnePiece/Products/Search?searchString=<Nummer>                      keine Version bekannt
```

Beispiel, der Link, mit dem der Nutzer am 20.12.2026 zeigte, wohin der Knopf führen soll — Loki
OP17-119 in „The Dominance of God", Produkt 923824:
`https://www.cardmarket.com/de/OnePiece/Products/Singles/The-Dominance-of-God/Loki-OP17-119-V2?sellerCountry=7`.
Ein Test in Node und einer in Dart prüfen, dass genau diese Adresse entsteht.

**Warum nicht mehr `/Products?idProduct=…`.** v0.16.0 öffnete diese Kurzform (aus
[go-cardmarket `urls.go`](https://github.com/mtgban/go-cardmarket/blob/main/urls.go), `BuildURL`).
Am Gerät verlangte Cardmarket dort eine **Anmeldung**. Bei Magic leitet die Kurzform auf die
Produktseite weiter, bei One Piece offenbar nicht; das Internet-Archiv hat sie für One Piece nie
aufgenommen. Die Namens-Adressen dagegen sind öffentlich, auch mit `?sellerCountry=` in echten Links.

**Der Kartenteil folgt einer festen Regel** (`adressTeil` in `scripts/cardmarket-adressen.js`):
Akzente werden zum Grundbuchstaben, alles außer Buchstaben, Ziffern, Leerzeichen und Bindestrich
fällt weg, Folgen aus Leerzeichen und Bindestrichen werden ein `-`. Belegt an echten Adressen:

| Name bei Cardmarket | Adressteil |
| --- | --- |
| `Monkey.D.Luffy (OP01-024)` | `MonkeyDLuffy-OP01-024` |
| `Eustass""Captain""Kid (OP05-074)` | `EustassCaptainKid-OP05-074` |
| `Kin´emon (OP02-025)` | `Kinemon-OP02-025` |
| `One, Two, Jango` · `Bell-mère` · `Red/Black Sabo` | `One-Two-Jango` · `Bell-mere` · `RedBlack-Sabo` |
| `Ace & Sabo & Luffy` · `Don!! (OP17 Luffy)` · `Tony Tony.Chopper` | `Ace-Sabo-Luffy` · `Don-OP17-Luffy` · `Tony-TonyChopper` |

Ein Abgleich mit 253 archivierten Adressen ergab 242 genaue Treffer; die 11 Abweichungen sind
ältere Aufnahmen vor Katalogänderungen oder DON-Karten. Ergeben zwei verschiedene Namen einer
Ausgabe denselben Teil, bekommt keiner eine Adresse (im echten Katalog: kein Fall).

**V-Zählung.** Steht derselbe Name mehrfach in einer Ausgabe, hängt Cardmarket `-V1`, `-V2` … an —
nach Produktnummer, belegt an Suchtreffern mit Preis: Luffy OP01-024 (V1 ≈ 1 €, V2 ab 135 €), Kid
OP05-074 (V3 ab 680 €), Luffy P-001 über sechs Versionen (V3 ≈ 7.900 €), Zoro ST01-013, Sakazuki
OP16-065. Die Zählung gilt für den heutigen Stand: Alte Adressen ohne Zusatz wurden später zu V1/V2.
**Gegenbeleg:** Kin´emon OP02-025 in Paramount War — die ältere Nummer 696569 (Alt-Art, um 30 €)
ist V2, die jüngere 700860 (Normaldruck, unter 0,30 €) V1. Cardmarket hatte die Alt-Art vor dem Erscheinen angelegt.
Alle Belege passen zu „Normaldruck zuerst, dann nach Nummer".

Daraus die **sichere Regel** (`vNummerSicher`): Die Nummernfolge gilt nur, wenn das älteste Produkt
der Gruppe höchstens halb so viel kostet wie jedes andere — dann ergeben beide Lesarten dasselbe.
Sonst, oder wenn ein Preis fehlt, ist die V-Nummer **unsicher (0)**, und der Knopf öffnet die
Versions-Übersicht der Karte. Geraten wird nicht.

**Für den Ausgabeteil gibt es keine Regel.** OP16 heißt `OP16`, OP17 `OP17`, OP18 dagegen
`The-Dominance-of-God`; ST01 heißt `STARTER-DECK-Straw-Hat-Crew`, „Romance Dawn (Non-English)"
`Romance-Dawn-Japanese` (umbenannt, die Adresse blieb), Cardmarket schreibt sogar
`Starter-Deck-Green-Jewlery-Bonney`. Deshalb eine gepflegte Tabelle,
`scripts/cardmarket-ausgaben.json`: je idExpansion der Pfad und die **Belege** — echte Adressen aus
Suchmaschinen-Treffern, aus den Adresslisten des Internet-Archivs (CDX) oder vom Nutzer. Inhalte
archivierter Cardmarket-Seiten wurden nicht gelesen, cardmarket.com selbst nicht abgerufen.
`grund` sagt, warum der Beleg genau diese Ausgabe trifft:

| grund | Bedeutung |
| --- | --- |
| A | `idExpansion=` steht im Link (Filter-Adressen aus dem Archiv) |
| E | die Produkt-Adressen passen nur zu dieser Ausgabe — mit V-Zusatz braucht die Ausgabe mindestens n Produkte dieses Namens, ohne Zusatz eins (alte Suchtreffer); höchstens jede zehnte Adresse darf abweichen |
| Z | von den passenden hat nur diese den Sprachzusatz des Pfads (`-Asia-Region-Legal`, `-Non-English`/`-Japanese`) |
| N | Name oder Seitentitel entscheidet (`-Japanese` gilt wie `-Non-English`) |
| X | die einzige noch nicht anders belegte — nur mit mindestens zwei Produkt-Adressen |

`name` in der Tabelle ersetzt unseren erschlossenen Anzeigenamen, wenn der Seitentitel einen
anderen zeigt (5595 heißt bei Cardmarket „Ultra Deck: The Three Brothers").

| Werkzeug | Zweck |
| --- | --- |
| `node scripts/cardmarket-adressen.js [--titel "Seitentitel"] <Adresse> …` | nennt zu echten Adressen die passende Ausgabe, den Grund und eine fertige Tabellenzeile |
| `node scripts/cardmarket-adressen.js --pruefe` | prüft jede Zeile gegen den aktuellen Katalog (Rückgabewert 1 bei Befund) |
| täglicher Lauf (`import-cardmarket-prices.js`) | prüft ebenso und meldet Ausgaben ohne Pfad, sortiert nach automatisch zugeordneten Versionen |

**Format** in `versions.json`: je Version `[idProduct, idExpansion, Cent, [Motive], "Kartenteil", V?]`
— V fehlt ohne Zusatz, n heißt `-Vn`, 0 unsicher. Steht ein Kartenteil da, steht davor immer die
Motivliste, notfalls leer. Dazu oben `ausgabePfade {idExpansion: Pfad}`, nur für belegte Ausgaben.
Seit v0.16.1 hat **jede Nummer mit Produkt** eine Liste, auch mit nur einer Version — ihrer Adresse
wegen. App-Versionen bis 0.16.0 lesen nur die ersten vier Stellen, der Preisalarm nur drei.

Stand 20.12.2026: 103 Ausgaben belegt. Von 12.471 Versionen führen 8.181 (66 %) direkt auf ihre
Produktseite, von den 4.826 automatisch zugeordneten 4.234 (88 %); 1.254 haben eine unsichere
V-Nummer. Ohne Pfad mit automatischen Versionen: 6645 „Starter Deck: Yellow Eustass ‚Captain'
Kid" (15) und 6770 „Set Sail Deck Set" (2) — dort öffnet der Knopf die Versions-Übersicht. Neue
Belege brauchen kein App-Update: Der tägliche Lauf verteilt sie.

`cardmarket_link.dart` baut die Adressen und den Knopf, `LinkChannel.kt` öffnet sie.

| Entscheidung | Begründung |
| --- | --- |
| Namens-Adresse statt `/Products?idProduct=` | die Kurzform führte bei One Piece zur Anmeldung (oben) |
| Unsichere Seite → Versions-Übersicht | eine falsche Version mit Filter sähe richtig aus und zeigte falsche Preise. Die Übersicht ist eine echte Cardmarket-Seite (20 Adressen aus Archiv und Suche passen zur Regel); dort wählt man die Version mit einem Tipp |
| Tabelle nur mit Beleg, geprüft gegen den Katalog | ein erfundener Pfad führte auf eine Fehlerseite; ein veralteter fällt im täglichen Lauf auf |
| Filter `sellerCountry=7` | Länder-Nummern in [go-cardmarket `types.go`](https://github.com/mtgban/go-cardmarket/blob/main/types.go): Austria=1 … Germany=7 … Netherlands=23; der Link des Nutzers trägt denselben Filter |
| Geöffnet wird die Version, nach der sich der Preis richtet (`versionFuer`) | eigene Wahl → automatische Version des Motivs → Produkt des Katalogpreises, wenn es in der Liste steht → sonst Suche. Dieselbe Reihenfolge wie `_priceOf` in main.dart — sonst zeigte die Seite eine andere Karte als den Betrag in der App. Dafür reicht `KartenUmgebung.wahlVon` die Wahl in die Katalog-Details |
| Pfeil-Symbol an jeder Versionszeile | zum Vergleichen; in der Sammlung wählt die Zeile selbst weiterhin die Version |
| Browser-Tab (Custom Tab, `androidx.browser`) statt WebView | der Browser hat Login und Cookie-Zustimmung des Nutzers, die Cloudflare-Prüfung läuft dort ohne Umweg, und es braucht kein Flutter-Plugin (wie bei WorkManager). „Zurück" führt in die App |
| Gezielt der Browser (`CustomTabsClient.getPackageName` + `setPackage`), dafür `<queries>` mit `CustomTabsService` im Manifest | sonst könnte eine andere App, die cardmarket.com-Links abfängt, die Seite ohne den Filter öffnen. Ohne den `<queries>`-Eintrag sieht die App ab Android 11 keinen Browser |
| Kanal öffnet nur `https` | er ist nur für Webseiten gedacht |
| Kein Browser: Dialog mit „Adresse kopieren" statt SnackBar | eine SnackBar läge unter dem Kartenblatt |

**Nur am Gerät prüfbar** (v0.16.1): Loki OP17-119 in der Version „The Dominance of God" öffnet
genau den Link oben, ohne Anmeldung und mit Filter Deutschland; Kin´emon OP02-025 öffnet die
Versions-Übersicht; eine Starter-Deck-Karte öffnet ihre Produktseite; „Zurück" führt in die App.

### Diagramme

Eigener `CustomPainter` (`line_chart.dart`), kein Paket — passend zur Projektlinie. Gestaltet nach
den dataviz-Regeln: 2-px-Linie, Fläche als 10-%-Hauch, Endpunkt mit Ring in der Flächenfarbe,
haardünne durchgezogene Hilfslinien, Achsentext in Textfarbe. Antippen zeigt eine einrastende
senkrechte Linie mit Wert und Datum; dieselben Werte gibt es als Liste.

Die Diagrammfarben sind **gerechnet, nicht geschätzt**: Das App-Gold `#FFB703` liegt bei
OKLCH-Helligkeit 0,825 und fiel beim Palettenprüfer durch (zulässig auf dunklem Grund: 0,48–0,67).
Deshalb `kChartLinie = #BD8701` — derselbe Farbton, auf 0,66 abgestuft. Grün für „komplett" ist
neben dem Gold bei Rot-Grün-Sehschwäche nur knapp unterscheidbar (ΔE 7,5) und erscheint deshalb nie
allein, sondern immer mit Haken und dem Wort „komplett".

**Fallstrick:** `build-db.js` baut den Katalog von Grund auf neu. Ohne Gegenmaßnahme würde das
die Preise und Bild-Fingerabdrücke löschen, die Schritt 2 und 3 hinzugefügt haben. Das Skript
übernimmt sie deshalb aus der vorhandenen Datei (`carryOver`). Wenn du dort etwas änderst, achte
darauf, dass das erhalten bleibt — sonst sind nach einem Lauf still alle Preise weg.

### Datenquellen

| Was | Woher | Besonderheit |
| --- | --- | --- |
| Kartenkatalog | npm `one-piece-card-game-json` | englischer + japanischer Katalog |
| Kartenbilder | `en.onepiece-cardgame.com` | direkt verlinkt, nicht mitgeliefert |
| Preise | `downloads.s3.cardmarket.com` | Spiel-ID **18** = One Piece |
| Preisverlauf | Git-Historie von `docs/data/prices.json` | seit 04.10.2026, ein Stand pro Tag |
| Set-Namen | Feld `card_sets` im npm-Paket | siehe oben |
| Turnierdecks, Platzierungen | `onepiecetopdecks.com` | Seitenliste aus deren Sitemap |
| Siegquoten, Online-Turniere | `play.limitlesstcg.com/api` | offizielle Schnittstelle, ohne Schlüssel, 50 Anfragen in 5 Minuten; Beschreibung unter `docs.limitlesstcg.com/developer.html` |

---

## 4. Wie die Erkennung funktioniert

```
Kamerabild (NV21)
   │
   ├─► ML Kit Texterkennung (auf dem Gerät, lateinische Schrift)
   │      └─► Rohtext
   │             └─► card_matcher: Kartennummer suchen (OP07-055)
   │                    └─► tolerant gegen OCR-Fehler, nur real existierende IDs
   │
   └─► image_hash: Fingerabdruck des Rahmeninhalts
          └─► entscheidet bei mehreren Artworks zur selben Nummer

   Beides zusammen -> Kandidat
          └─► muss 2× gelesen werden
                 └─► wandert in die Sammlung (scan_ablauf.dart)
```

### Warum die Kartennummer und nicht der Name

Der Name allein führt zu Fehltreffern: Viele Karten heißen gleich, und Namen anderer Karten stehen
im Effekttext. Beim Scannen von „Snake Dance" wurden reihum „Gina" und „Portgas.D.Ace" erkannt,
weil deren Namen auf der Karte stehen.

**Deshalb: Ohne gelesene Kartennummer wird nichts übernommen.** Der Name dient nur noch als
Gegenprobe (`how == 'number+name'`) und als Hinweis an den Nutzer, wenn die Nummer unlesbar war.

Die Nummernerkennung ist bewusst tolerant (`_candidateRe` in `card_matcher.dart`): OCR liest oft
`oo01.001` statt `OP01-001`. Es werden Varianten gebildet und **nur akzeptiert, was einer real
existierenden Karten-ID entspricht** — dadurch sind Falschtreffer praktisch ausgeschlossen.

### Warum zweimal bestätigen

Ein einzelner Fehlgriff landete sonst sofort in der Sammlung. Die Regeln stehen in `ScanAblauf`
(`scan_ablauf.dart`), ohne Kamera und mit übergebener Uhrzeit prüfbar:

| Regel | Begründung |
| --- | --- |
| 2 Lesungen; 4, wenn nur die Karte feststeht, nicht die Ausgabe; 3, wenn der Bildvergleich verschiedene Motive nannte | je unsicherer, desto länger hinsehen |
| Eine falsche Lesung dazwischen setzt nicht zurück; gezählt wird je Karte, die häufigste gewinnt | vorher kam eine Karte nie an, wenn jedes zweite Bild danebenlag |
| Eine Lesung gilt 4 s, bei Spielen mit vielen Ausgaben 8 s, mindestens aber drei weitere Bilder lang | auf langsamen Geräten passten vier Lesungen nie in ein festes Fenster: v0.18.0 blieb im Emulator endlos bei „suche die Ausgabe …" stehen |
| Nach der ersten Lesung folgt das nächste Bild schon nach 120 statt 350 ms | das ist die Zeit, die man mit der Karte in der Hand wartet |
| Bleibt die Karte liegen, wird sie nicht noch einmal aufgenommen. Erst nach 2,5 s und mindestens zwei Bildern ohne sie, frühestens 5 s nach der Aufnahme, zählt sie als weiteres Exemplar | vorher kam eine liegen gelassene Karte alle paar Sekunden dazu |
| Nur am Namen erkannte Lesungen gelten für jede Karte dieses Namens; war die Nummer einmal lesbar, gewinnt sie gegen das Raten | im Emulator kam „Cloud“ 1-182 dreimal in die Sammlung, obwohl sie still lag: Ohne lesbare Nummer riet der Abgleich eine andere Cloud, und die erste galt als weggenommen |

### Warum der Scanner hing (untersucht für v0.19.0)

| Ursache | Behebung |
| --- | --- |
| Das Kamera-Plugin wandelt **jedes** Vorschaubild um, bis zu 30 in der Sekunde, auf dem Haupt-Thread, 3 bis 7 MB je Bild. Gebraucht werden drei bis acht | `SparsameKamera` fragt vor dem Umwandeln, ob das Bild gebraucht wird |
| Wird eine Kamera freigegeben, während die nächste startet, reißt das Plugin die neue mit: Ladekreis ohne Ende | `_kameraAnpassen` gleicht Soll und Ist ab; jeder Start wartet auf die letzte Freigabe |
| Antwortete die Texterkennung nicht, stand der Scanner bis zum Neustart der App | nach 8 s wird sie neu gestartet und bekommt danach jeweils doppelt so viel Zeit (ein langsames Handy käme sonst nie ans Ziel, im Emulator so gesehen); der Kamerastart gibt nach 12 s auf und bietet „Erneut versuchen" |
| Decklisten, Katalog und Preise wurden auf dem Oberflächen-Thread gelesen | `NetzDatei` liest sie in einem eigenen Isolate und nur, wenn sich etwas geändert hat |
| Preise und Decks lagen in den SharedPreferences: Android lädt die Datei beim Start ganz und schreibt sie bei jedem Scan ganz neu | jetzt eigene Dateien; die alten Einträge werden einmal gelöscht |
| Der Vergleich mit Lesefehlern rechnete bei Magic gegen alle 37.000 Namen | eine Maske der vorkommenden Buchstaben siebt vorher aus, ohne einen Treffer zu verlieren |

> **`camera_android_camerax` ist genau festgelegt** (`pubspec.yaml`). `SparsameKamera` greift auf Bausteine
> zu, die das Plugin nicht öffentlich anbietet. Vor einem Wechsel der Version `onStreamedFrameAvailable`
> vergleichen und `sparsame_kamera_test.dart` laufen lassen.

### Artwork-Unterscheidung

Zu **1.144 Kartennummern gibt es mehrere Motive** (Normalversion, Parallelen, SP-Karten,
Nachdrucke), bei identischer Nummer und identischem Namen. Am Text sind sie nicht unterscheidbar.

Lösung: `scripts/build-image-hashes.js` lädt die Bilder aller dieser Motive (3.475 Stück, Stand
v0.14) und berechnet je einen dHash (9×8 Graustufen, waagerechte Nachbarvergleiche, 64 Bit). Die
App berechnet denselben Hash aus dem Kamerabild (`image_hash.dart`) und nimmt das ähnlichste Motiv.

**Beide Berechnungen müssen identisch bleiben** — die in JavaScript (`build-image-hashes.js`) und
die in Dart (`image_hash.dart`). Ändert man eine, passen die Werte nicht mehr zusammen und die
Zuordnung wird zufällig.

**Die Entscheidungsregel (`CardMatcher._pickVariant`):**

1. Kandidaten sind alle Motive mit Fingerabdruck. Motive, die höchstens `kArtworkTwinBits`
   (4 Bit) vom besten Kandidaten entfernt sind, zeigen **dasselbe Bild** (619 solche Paare, meist
   Nachdrucke `_r`) — unter ihnen gilt das mit dem kleinsten Platz, also die Normalversion.
2. Der Abstand zum nächsten **anderen** Bild muss mindestens `kArtworkDecisionMargin` (4 Bit)
   größer sein. Sonst: Normalversion (Rückfall), der Nutzer schaltet in den Details um.

**Warum seit v0.14 alle Motive** (bis v0.13 nur Normalversion und `-ALT`): Gemessen mit
simuliertem Kamerarauschen — zufällig gekippte Bits im Fingerabdruck, alle 3.293 Motive mit
Fingerabdruck, je 5 Versuche (`scripts`-unabhängig nachgebaut im Test „Bildvergleich mit
Kamerarauschen"):

| Rauschen | Normal/-ALT, alte Regel | Normal/-ALT, neue Regel | weitere Motive, neue Regel |
| --- | --- | --- | --- |
| 6 Bit | 99,3 % | 99,0 % | 96,5 % |
| 10 Bit | 98,4 % | 97,8 % | 94,0 % |
| 14 Bit | 97,5 % | 96,7 % | 90,6 % |

Ein **falsches** Motiv wählen beide Regeln praktisch nie (höchstens 2 von 16.465 Versuchen) —
was misslingt, fällt auf die Normalversion zurück. Der Preis: unter einem Prozentpunkt bei
Normal/`-ALT`. Der Gewinn: SP-Karten und weitere Parallelen werden überhaupt erst erkannt (Anlass:
OP17-040 als SP-Karte aus dem OP-18-Display, gemeldet vom Nutzer). Echte Kamerafotos ersetzen
diese Simulation nicht; sie ist eine Untergrenze für Rauschen, keine für Spiegelungen.

### Der Import benutzt dieselbe Nummernerkennung

`collection_import.dart` löst Nummern in zwei Stufen auf: erst normalisiert (`OP1-1` → `OP01-001`),
dann über `CardMatcher.findNumber` — dieselbe Funktion, die auch die Kamera benutzt. Sie fängt
`OPO1-001` ab, weil sie Präfixe mit Hamming-Abstand 1 prüft und `O`/`0` sowie `I`/`1` tauscht.

**Wichtig und leicht zu übersehen:** Die Toleranz greift nur im **Präfix**. Der dreistellige
Zahlenteil muss stimmen — `OPO1-OO1` wird *nicht* gefunden. Grund ist `_candidateRe`, das dort
`\d{3}` verlangt. Das ist bewusst so: Akzeptiert wird ausschließlich, was einer real existierenden
Karten-ID entspricht, und je mehr Toleranz im Zahlenteil, desto eher trifft man die falsche Karte.

Drei Entscheidungen, die beim Import bewusst so getroffen wurden:

| Entscheidung | Begründung |
| --- | --- |
| **Eigener CSV-Leser** statt eines Pakets | Rund hundert Zeilen, vollständig testbar. Das Projekt kommt auch sonst ohne Zusatzpakete aus, wo es sich vermeiden lässt (Netzzugriffe über nacktes `HttpClient` statt `http`) |
| **`file_selector` statt `file_picker`** | Von flutter.dev gepflegt, macht nur „eine Datei öffnen". R8 ist in diesem Projekt abgeschaltet, weil ML Kit sonst stirbt — jede weitere native Abhängigkeit ist in dieser Lage ein Risiko, das sich erst auf dem Gerät zeigt |
| **Datei-Auswahl ohne Typfilter** | Android graut Dateien aus, deren MIME-Typ nicht im Filter steht. Eine über Chrome geladene CSV kommt oft als `application/octet-stream` an, eine aus WhatsApp als `application/vnd.ms-excel`. Geprüft wird deshalb der **Inhalt**, nicht der angebliche Typ |

`Deck.parseCardList` (`deck_model.dart`) wird **nicht** wiederverwendet. Sie ist für ein maschinell
erzeugtes Format gebaut (`indexOf('x')`, Trennung nur am Leerzeichen) und scheitert an
`4x OP01-001`, `OP01-001 x3` und am Unicode-`×`. Sie hat eigene Tests und bedient die Deck-Pipeline —
anfassen bringt Risiko ohne Gewinn. Ein Test sichert ab, dass beide Parser auf der strengen Form
`NxID` dasselbe liefern.

---

## 5. Preise: das kniffligste Thema

### Das Problem

Cardmarket führt **pro Kartennummer im Schnitt 4,5 Produkte**, teils über 20: Booster-Druck,
Parallelen, Nachdrucke in späteren Produkten, Promos, Turnierpreise — und je Booster eine
asiatische („Asia Region Legal") und eine japanische Auflage („Non-English"). Die Preise liegen
weit auseinander: OP17-040 gibt es viermal zwischen 0,06 € und 74 €, OP01-006 siebzehnmal.

Der Einzelkarten-Export nennt je Produkt nur Name, Nummer und **Ausgabe-ID** (`idExpansion`).
Innerhalb einer Ausgabe heißen alle Versionen einer Nummer gleich. Bandais Katalog kennt umgekehrt
jedes Motiv mit Bild und Produkt, aber keine Cardmarket-Nummern. Eine feste Zuordnung wie bei
Scryfall (dort trägt jeder Druck seine `cardmarket_id`) gibt es für One Piece nicht — sie muss
abgeleitet werden.

### Die Lösung (seit v0.13, `scripts/cardmarket-zuordnung.js`)

1. **Ausgaben bekommen Namen** über die versiegelten Produkte derselben Ausgabe
   (`products_nonsingles_18.json`): „The World's Strongest Warriors Booster (Asia Region Legal)"
   → Ausgabe 6723 = „The World's Strongest Warriors (Asia Region Legal)". 145 von 153 Ausgaben
   bekommen so ihren Namen; der Rest sind gemischte Promo-Sammlungen („Promos · Nr. 5262").
   Regeln: gemeinsamer Wortanfang aller Produkte, sonst der häufigste Name; bei gemischten
   Ausgaben nur ein Anfang, den mindestens 60 % teilen, oder ein einzelnes kleines Produkt.
2. **Originalausgabe je Set** = die englische Ausgabe, in der das Set die meisten Karten stellt
   (mindestens die Hälfte). Ausgaben mit Sprach-/Regionszusatz kommen nie in Frage.
3. **Jedes Motiv sucht seine Ausgabe** über Bandais Produktangabe: eigenes Set → Originalausgabe;
   sonst per Set-Code (`[ST-15]`) oder Namensvergleich („One Piece Card the Best" → „The Best").
   Genommen wird die erste passende Ausgabe, die die Nummer überhaupt führt.
4. **Innerhalb der Ausgabe nach Preis verteilt:** Normalversion und Nachdrucke (`_r`) bekommen
   die günstigsten Versionen, Parallelen (`_p`) die teuersten.
5. **Ausweichregeln, alle „unsicher":** Das Grundmotiv bekommt immer einen Preis (günstigste
   freie Version ohne Zusatz); ein Nachdruck ohne eigene Version den der Normalversion; eine
   Alt-Art eine freie Version der eigenen Originalausgabe (Promo-Alt-Arts liegen bei Cardmarket
   in der Promo-Ausgabe). **Aus fremden Promo-Sammlungen wird nie geraten** — bei OP01-006 wäre
   das eine Turnier-Version für 5.000 € gewesen.

Stand 24.11.2026: 4.624 von 4.958 Motiven haben einen Preis — 2.404 eindeutig, 1.518 als
Normal/Parallele-Paar, 702 unsicher. Ohne Preis bleiben vor allem Turnier- und Sammelmotive ohne
erkennbares Cardmarket-Gegenstück; dort wählt der Nutzer selbst.

**Alle Versionen sind in der App wählbar** (`docs/data/versions.json`, täglich, 586 KB, gzip
138 KB): je Nummer `[idProduct, idExpansion, Cent, [Motive], "Kartenteil", V?]`, die Motive sind
die Plätze, deren automatische Version das ist (0 Normal, 1 `-ALT`, k `-ALTk`); Kartenteil und V
bilden die Adresse der Produktseite (Abschnitt 3, „Angebote auf Cardmarket"). Bewusst eine eigene Datei: App-
Versionen bis 0.12 lesen `prices.json` streng und verlören bei einem geänderten Format alle
Tagespreise. `prices.json` behält deshalb sein Format, inklusive `options`.

### Der Fehler bis v0.12: japanische Preise für OP05 bis OP16

Die erste Fassung nahm als Originalausgabe die **zuerst angelegte** „reine" Ausgabe (90 % eines
Sets). Japanische Booster erscheinen aber Monate vor den englischen, und Cardmarket legt ihre
Ausgabe „(Non-English)" zuerst an. Ergebnis: Für **OP05 bis OP13, EB01 und EB02** zeigte die App
die Preise der japanischen Auflage, für **OP14 bis OP16 und EB03** die der asiatischen. Nur OP01
bis OP04 und OP17 waren englisch. Aufgefallen bei der Frage, ob die App ihre Preise „wie Scryfall"
ermittelt. Der Test `Echte Daten: keine Originalausgabe in anderer Sprache` in
`scripts/cardmarket-zuordnung.test.js` und der gleichnamige Dart-Test verhindern die Rückkehr.

Der Preisverlauf vor dem 24.11.2026 bleibt falsch — die englischen Preise jener Tage wurden nie
gespeichert. Der Wertverlauf macht an dem Tag deshalb einen Sprung; die App-Anleitung sagt das.

### Tagesaktualität und die Wahl des Nutzers

Die Preise stecken **nicht** fest in der App. `docs/data/prices.json` und `docs/data/versions.json`
werden täglich per GitHub Action aktualisiert, die App lädt sie beim Start. Ohne Netz gelten die
zuletzt geladenen, davor die mitgelieferten (`assets/versions.json`).

Die Wahl des Nutzers wird als **Cardmarket-Produktnummer** gespeichert (`versionChoice` in
`collection_v2`). Bis v0.12 war es der **Platz in der Preisliste** — der zeigte auf eine andere
Version, sobald sich zwei Versionen im Preis überholten, also jeden Tag ein paar. Alte Plätze
werden beim ersten Start einmalig übersetzt (`produktZumAltenPlatz`).

---

## 6. Was nicht funktioniert — bitte nicht erneut versuchen

Diese Wege wurden untersucht und sind Sackgassen. Die Begründung steht dabei, damit man sie bei
geänderter Lage neu bewerten kann.

### Cardmarket-API

Geschlossen. Cardmarkets eigene Hilfeseite: *„Currently, we are not accepting applications for
access to the Cardmarket API."* Im Juli 2025 wurde erklärt, die öffentlichen Export-Dateien
**ersetzen** die Pläne zur Ausweitung des API-Zugangs. Es gibt ein Partnerprogramm (TCG PowerTools,
Scryfall), aber keinen veröffentlichten Bewerbungsweg.

### Die Sammlung direkt bei Cardmarket hochladen (geprüft am 2026-12-19)

Geht nicht. Cardmarket nimmt **von privaten Konten keine Datei** an — einen Massen-Upload in den
Bestand gibt es nur über Partnerdienste wie **TCGPowerTools**, die sich mit dem Cardmarket-Konto
verbinden und CSV-Dateien mit der Cardmarket-Produktnummer (`cardmarketId`) annehmen. Deshalb
schreibt die App ihre Cardmarket-CSV in genau diesem Format (Abschnitt 3, „Export"). Die
**Wunschlisten** („Wants") nehmen dagegen Text an — Zeilen wie `4x Nami OP01-016`.

Quellen: [Cardmarket-Bulk-Upload per CSV](https://neosatoshi.com/guides/cardmarket-bulk-upload-csv-import),
[TCGPowerTools-Anleitung](https://neosatoshi.com/de/guides/tcgpowertools-guide); Konverter anderer
Leute, an denen sich das Format ablesen lässt:
[eg-to-cm](https://github.com/skutaada/eg-to-cm),
[OPFormatConverter](https://github.com/Boiminik/OPFormatConverter),
[cardmarket-bulk-import](https://github.com/PedroPerpetua/cardmarket-bulk-import).

### Preis-APIs anderer Anbieter (Marktüberblick, geprüft am 2026-11-13)

Die Frage „gibt es statt der Export-Dateien eine API?" wurde einmal gründlich durchgesehen. Ergebnis
in Kurzform: **Für den europäischen Markt in Euro gibt es nichts Besseres als die Cardmarket-Exporte.**
Jeder Anbieter, der EUR-Preise verspricht, gibt genau diese Daten weiter — gegen Geld und mit
ungeklärter Lizenz.

| Anbieter | Markt / Währung | Urteil |
| --- | --- | --- |
| **CardTrader** (`api.cardtrader.com/api/v2`) | EU / **EUR** | **Einziger echter Kandidat**, siehe unten |
| **tcgcsv.com** | USA / USD | Brauchbar als kostenlose Zweitmeinung, siehe unten |
| Scrydex | USA / USD | Ab 29 $/Monat. One Piece ist *Beta*, Preisquelle für One Piece nicht genannt. AGB verbieten „mirror, or commercially exploit" — unser Pipeline-Prinzip (Daten ins öffentliche Repo spiegeln) wäre damit ausgeschlossen |
| BerryWallet / PokéWallet | USD **und EUR** | Liefert erklärtermaßen Cardmarket-Werte (`avg`, `low`, `trend`, `avg1/7/30` — dieselben Felder wie unsere Exporte) für 20 €/Monat. Nirgends steht, woher diese Cardmarket-Daten stammen oder ob die Weitergabe lizenziert ist. Bezahlen für Daten, die wir offiziell und kostenlos bekommen |
| apitcg.com | USD | Doku-Route liefert 404, kein Betreiber erkennbar, One-Piece-Preise nicht belegt. Nicht verwertbar |
| optcgapi.com | nicht angegeben | Kostenloses Ein-Personen-Hobbyprojekt, keine Auth. Währung, Preisquelle und Feldnamen sind nirgends dokumentiert, letzter Update-Eintrag März 2026. Höchstens als Kartendaten-Reserve |

**CardTrader** ist deshalb interessant, weil die API **Angebotsebene** liefert und damit genau das
aufmacht, was bei Cardmarket verschlossen ist (siehe nächster Abschnitt):
`GET /marketplace/products?expansion_id=…` gibt je Blueprint die 25 günstigsten Angebote mit
`price.cents` + `price.currency` (EUR), `properties_hash.condition`, Sprache, `quantity` und
`user.country_code`. Auth per `Authorization: Bearer <token>`, Limits 200 Anfragen/10 s allgemein,
10/s auf den Marktplatz.

Drei Dinge vor einem Einbau klären:
1. **Kommt man überhaupt an einen Token?** Die offizielle Doku (`cardtrader.com/en/docs/api/full`)
   antwortet automatisierten Abrufen mit HTTP 403 und war nicht lesbar. Sie sagt laut Suchtreffern
   „obtain the auth token inside the settings page on your CardTrader profile"; mehrere
   Drittanbieter-Integrationen behaupten dagegen, es brauche ein aktives Verkäuferkonto mit
   bestimmtem Plan. **Ungeklärt — im eingeloggten Profil nachsehen.**
2. **Anderer Markt.** CardTrader ist deutlich kleiner als Cardmarket. Bei Nischenkarten können ein,
   zwei Angebote den „Preis" bestimmen. Es ersetzt Cardmarket nicht, es ergänzt es.
3. **Nur günstigste Angebote, keine Historie.** Aus 25 Angeboten lässt sich ein „ab X €" bilden,
   kein Trend und kein Durchschnitt. `price_cents` taucht nur beim CSV-Import auf, in der
   Marktplatz-Antwort ist der Preis ein Objekt.

**tcgcsv.com** ist geprüft und passt technisch perfekt zu unserer Pipeline (täglicher Abruf per
Action, App lädt fertige JSON): Kategorie **68** = One Piece Card Game, Abruf über
`https://tcgcsv.com/tcgplayer/68/{groupId}/prices`, Felder `lowPrice`, `midPrice`, `highPrice`,
`marketPrice`, `directLowPrice`, `subTypeName`, Aktualisierung täglich gegen 20:00 UTC, Archiv
zurück bis 2024-02-08. Zur Erlaubnis sagt die FAQ wörtlich: *„How do I get permission to use
TCGCSV? You don't. Permission is implicit."* Auflagen: höchstens ein Sync pro Tag, vorher
`last-updated.txt` prüfen, eigener `User-Agent`, keine Abrufe direkt aus der App heraus, unter
10.000 Anfragen/24 h. **Aber: US-Markt in Dollar.** Für einen deutschen Sammler ist das eine
Zweitmeinung, kein Ersatz.

### Preise nach Verkäuferland oder Kartensprache

Nach Verkäuferland und Zustand nicht möglich. Die Export-Dateien enthalten nur europaweite
Aggregate (`avg`, `low`, `trend`, `avg1`, `avg7`, `avg30`, jeweils auch für Foil). Verkäuferland
und Zustand existieren bei Cardmarket nur auf **Angebotsebene** — erreichbar nur über die API
oder die Website.

> **Ausweg seit v0.16.0:** Die App zeigt die Angebote nicht selbst, sondern öffnet Cardmarkets
> Produktseite der richtigen Version mit dem Filter „Verkäufer aus Deutschland" (Abschnitt 3,
> „Angebote auf Cardmarket"). Seit v0.16.1 über die Namens-Adresse — die Kurzform
> `/Products?idProduct=` führte bei One Piece auf die Anmeldung (am Gerät festgestellt am 2026-12-20).

**Nach Sprache doch** (seit v0.13 erkannt): Japanische und asiatische Drucke führt Cardmarket als
**eigene Ausgaben** („… (Non-English)", „… (Asia Region Legal)"). Über die Namen der versiegelten
Produkte sind sie erkennbar und in der App als Version wählbar.

> Teilweise entschärft: Über die CardTrader-API (oben) wären Zustand, Sprache und Verkäuferland
> erreichbar — allerdings für CardTrader-Angebote, nicht für Cardmarket-Angebote.

### cardmarket.com auslesen

Die Website steckt vollständig hinter einer Cloudflare-Prüfung. Selbst `robots.txt` kommt nur als
JavaScript-Challenge zurück. Das ist ein klares „automatisierte Zugriffe unerwünscht" — wurde
deshalb nicht weiterverfolgt. Der **Datei-Server** `downloads.s3.cardmarket.com` ist davon nicht
betroffen und ausdrücklich zur Nutzung freigegeben.

### Meta-Daten von EGMAN, OPlayTCG und TCG Matchmaking (geprüft am 2026-12-26)

| Seite | Antwort auf einen automatischen Abruf |
| --- | --- |
| `oplaytcg.com/de/meta-stats` | 403, Cloudflare-Sperre |
| `stats.tcgmatchmaking.com/decklist` | 403 |
| `deckbuilder.egmanevents.com` | Die Seite lädt, ihre Datenschnittstelle antwortet außerhalb der Seite mit „Forbidden" |

Technisch ließe sich das umgehen (vorgetäuschte Herkunft, unsichtbarer Browser, der in der Seite
eingebettete Schlüssel). Das ist bewusst nicht geschehen: Die Betreiber sagen damit nein. Der Weg zu
eigenen Ansichten dieser Daten führt über ihre **Erlaubnis** — eine Anfrage, am ehesten bei EGMAN.
Bis dahin öffnet die App die Seiten im Browser; EGMAN bekommt das gewählte Set mit (`?format=OP18`).

### Weitere Ranglisten-Seiten für die neuen Spiele (geprüft am 2026-12-26)

| Seite | Warum die App sie nur verlinkt |
| --- | --- |
| EDHREC, MTGGoldfish, EDHTop16, ScrollVault | automatisches Auslesen untersagt oder abgewiesen |
| Playgroup.gg, Webseiten samt Precon-Rangliste | Auslesen untersagt. Erlaubt ist nur die öffentliche Schnittstelle, und die kennt keine Precons |
| inkDecks, lorcana.gg, dragonball.gg (dotgg) | weisen automatische Abrufe ab oder untersagen sie |
| db-fusionworld.com, deckplanet.net | ebenso; für Fusion World blieb keine freie Quelle mit Ranglisten |

Auch hier gilt: nicht umgehen. Der Weg führt über eine Anfrage bei den Betreibern.

### Englischen vom japanischen Druck unterscheiden

Nicht zuverlässig möglich. Beide tragen dieselbe Kartennummer in lateinischer Schrift. Das Artwork
ist meist identisch, nur der Kartentext unterscheidet sich — zu wenig für einen 64-Bit-Bildhash.
Eine Spracherkennung bräuchte ein zusätzliches japanisches ML-Kit-Modell in der App. Die Preise
ließen sich inzwischen trennen (die japanischen Drucke liegen in den „(Non-English)"-Ausgaben),
deshalb wählt der Nutzer seine Version in den Kartendetails selbst.

**Hinweis:** Der „japanische" Katalog des npm-Pakets enthält trotz des Namens dieselben lateinischen
Namen und englischen Effekttexte — nur die Bildadressen unterscheiden sich. Japanische Karten
werden deshalb ohnehin erkannt. Aufgenommen wurden lediglich die 115 Karten, die nie auf Englisch
erschienen sind (`jpOnly`).

---

## 7. Stolpersteine, die Zeit gekostet haben

**Das Kamerabild ragte in die Kopfzeile (bis v0.18.0).** `FittedBox` mit `BoxFit.cover` schneidet von sich
aus **nichts** ab. Seit über dem Scanner eine Zeile mit dem Spielnamen steht, lag das Bild darüber und
verdeckte sie zum Teil. `clipBehavior: Clip.hardEdge` behebt das.

**Die Lampe meldet ihren Fehler nicht als Fehler.** `setFlashMode(torch)` kehrt auf einem Handy ohne Lampe
normal zurück; das Plugin schickt die Meldung nur über `onCameraError`. Außerdem merkt es sich „an" über
die Freigabe der Kamera hinaus und schaltet beim nächsten Mal nicht mehr ein — deshalb schaltet
`SparsameKamera.dispose` sie vorher aus.

**R8 zerlegt ML Kit.** Der Release-Build lief, aber jede Bilderkennung scheiterte zur Laufzeit mit
`InputImageConverterError … NullPointerException`. Ursache: R8 entfernt Teile, die ML Kit erst zur
Laufzeit über Reflection lädt. Deshalb ist `isMinifyEnabled = false` in `android/app/build.gradle.kts`.
Wer die Optimierung wieder einschalten will, braucht die Keep-Regeln aus `proguard-rules.pro` —
und muss es auf einem echten Gerät testen, nicht nur bauen.

**Gradle-Speicher.** Die Flutter-Vorlage setzt `-Xmx8G -XX:MaxMetaspaceSize=4G`. Auf einem Rechner
mit 16 GB RAM reichte das, um den Build abstürzen zu lassen. Steht jetzt auf 2 GB
(`android/gradle.properties`) — für dieses Projekt völlig ausreichend.

**PowerShell und UTF-8.** `Get-Content … | Set-Content` in Windows PowerShell 5.1 liest Dateien
ohne BOM als Windows-1252 und schreibt sie als UTF-8 zurück — dabei werden alle Umlaute zerstört.
Für Textersetzungen in Quelldateien `[System.IO.File]::ReadAllText` / `WriteAllText` mit
`UTF8Encoding($false)` verwenden. Zweimal passiert: am 13.11. in `ENTWICKLUNG.md` selbst, und beim
Release v0.10.0 las `release.ps1` die Notizdatei ohne `-Encoding UTF8` — „zurÃ¼ck" stand so in
`version.json` und wäre im Update-Dialog erschienen. Vor dem ersten Abruf korrigiert; das Skript
liest jetzt mit `-Encoding UTF8`.

**PowerShell-Pfade und .NET.** `Set-Location` ändert **nicht** das Arbeitsverzeichnis für
.NET-Methoden wie `[System.IO.File]::ReadAllBytes`. Dort absolute Pfade verwenden.

**PowerShell und stderr.** Windows PowerShell 5.1 macht aus jeder stderr-Zeile eines externen
Programms einen Fehlerdatensatz, sobald stderr umgeleitet wird. Mit `$ErrorActionPreference = 'Stop'`
bricht ein Skript dann mitten im Build ab, obwohl Flutter nur eine harmlose SDK-Warnung ausgab —
so beim ersten Release-Versuch von v0.9.0. `scripts/release.ps1` führt externe Programme deshalb
über `Nativ { … }` mit `'Continue'` aus und bewertet nur den Exitcode.

**Commit-Nachrichten mit Anführungszeichen.** `git commit -m @'…'@` zerlegt die Nachricht in
mehrere Argumente, sobald sie doppelte Anführungszeichen enthält (wieder PowerShell 5.1 beim
Übergeben an externe Programme). Längere Nachrichten in eine Datei schreiben und `git commit -F`
benutzen.

**Speicher beim Bauen.** Ein Release-Build im Hintergrund wurde einmal von Claude Code beendet, weil
der Rechner kaum noch freien Arbeitsspeicher hatte. Der Build braucht rund 2 GB. Vorher den freien
Speicher prüfen und lange Builds im Vordergrund laufen lassen. Nach `flutter clean` dauert ein Build
rund 7½ Minuten, ein Folgebuild gut eine Minute.

**onepiecetopdecks.com ist wählerisch.** Node-eigene `fetch`-Anfragen bekommen HTTP 403, `curl`
funktioniert. Und kurioserweise: eine kurze Plattform-Kennung (`Mozilla/5.0 (Windows NT 10.0;
Win64; x64)`) kommt durch, eine ausführliche Chrome-Kennung wird blockiert. Außerdem drosselt die
Seite bei schnell aufeinanderfolgenden Abrufen — daher 2,5 Sekunden Pause zwischen den Seiten.

**Die Kamera lief im Hintergrund weiter (bis v0.12).** Der Scanner sitzt im `IndexedStack` und
bleibt dort aufgebaut, auch wenn ein anderer Reiter offen ist. Seine Kamera lief deshalb immer -
mit Texterkennung alle 350 ms. Wer in der Sammlung blätterte und das Handy über Karten hielt,
bekam sie unbemerkt eingetragen; dazu kam der Akkuverbrauch. Jetzt bekommt `ScannerView` ein
`aktiv` (nur Reiter 0), gibt die Kamera beim Wechsel frei und verwirft eine Erkennung, die vor
dem Wechsel begonnen hat.

**Besitzzählung im Deck-Reiter.** `_ownedCount` lief für jede Abfrage einmal durch die ganze
Sammlung, mit zwei `toUpperCase` je Karte. Der Deck-Reiter fragt für rund 5.000 Turnierdecks mit
je 15 bis 20 Karten — bei 1.000 gesammelten Karten über 80 Millionen Vergleiche je Aufbau, und
weil der `IndexedStack` alle Reiter mit aufbaut, nach jedem einzelnen Scan. Jetzt wird je Aufbau
einmal gezählt (`_besitzZaehlen`).

**Netzabrufe ohne Zeitlimit.** `PriceStore` und `DeckStore` warteten ohne Limit (heute `NetzDatei`); in einem WLAN mit
Anmeldeseite hing die ganze Startkette, die Update-Prüfung wartete dahinter. Jetzt 15 s für den
Verbindungsaufbau, 20 bis 45 s für die Antwort - wie bei Update und Verlauf.

**Widget-Tests und echte Dateien.** Ein Test, der Schriften von der Platte lädt, hing endlos:
In `testWidgets` werden echte Dateizugriffe nur innerhalb von `tester.runAsync(...)` fertig.

**`| Select-Object -First` beendet Node mitten im Schreiben.** `node scripts/sync-cards.js |
Select-Object -First 2` sollte nur die Ausgabe kürzen — PowerShell beendet aber den Prozess,
sobald zwei Zeilen da sind. `assets/decks.json` blieb dabei mit **0 Byte** zurück; aufgefallen ist
es nur, weil danach ein Test scheiterte. `sync-cards.js` schreibt seitdem erst in eine `.tmp`-Datei,
vergleicht die Größe und benennt dann um — ein Abbruch hinterlässt die alte Datei, keine halbe.
Trotzdem: hinter Skripten, die Dateien schreiben, nie `Select-Object -First`; `-Last` liest alles.
Am 04.12. trotz dieses Hinweises wieder passiert: `build-db.js | Select-Object -First 5` beendete
das Skript, bevor es `sets.json` schrieb — aufgefallen nur, weil ein neuer Set-Name nicht ankam.
Sicher ist: Ausgabe erst in eine Variable (`$a = node …; $a | Select-Object -First 5`).

**Cardmarkets Datei-Server bricht gelegentlich ab** (`ECONNRESET`, am 04.12. zweimal
hintereinander). Dann lagen neue Produkte neben alten Preisen. `fetch-cardmarket.js` versucht es
seitdem bis zu viermal und prüft, ob die Datei vollständiges JSON ist.

**Deckmenge.** Die Seiten enthalten 13.441 Decks (Stand 26.12.2026), aber nur rund 2.000 Archetypen.
Ungefiltert wären das um die 8 MB — zu viel fürs Handy. Je Archetyp werden fünf behalten
(`MAX_JE_ARCHETYP`), im neuesten Set je Format 25 (`MAX_NEUESTES_SET`): Dort interessiert die
Auswahl am meisten. Ergibt 5.464 Decks und 1,86 MB.

**F-Secure blockiert `curl` aus Node (seit Dezember 2026, nur auf dem Entwicklungsrechner).**
`fetch-decks.js` startet `curl`; DeepGuard meldet das als `Exploit:W32/NodeLaunch.A!DeepGuard` und
beendet Node mit Exitcode 255. Das ist ein Fehlalarm auf ein Verhaltensmuster, wird aber nicht
umgangen: Das Skript läuft in der GitHub Action. Lokal neue Decks holen heißt
`gh workflow run update-decks.yml` und danach `git pull` und `node scripts/sync-cards.js`.
`fetch-meta.js` benutzt kein `curl` und ist nicht betroffen.

**Hinweise mit Knopf blieben stehen.** Seit einer neueren Flutter-Fassung gilt bei `SnackBar`
`persist = action != null`: Ein Hinweis mit „Rückgängig" verschwindet dann nicht mehr nach
`duration`, sondern erst durch Wegwischen. Alle Hinweise mit `action` setzen deshalb
`persist: false`.

**`CON.json` ist unter Windows verboten.** Das Magic-Set Conflux heißt CON, und CON ist ein
Gerätename. Node legte die Datei an, Git konnte sie weder aufnehmen noch auschecken. Die Verläufe der
neuen Spiele heißen deshalb `set-CON.json`.

**Zwei `flutter test` gleichzeitig hängen manchmal.** Beide legen das übersetzte Programm unter
`build/test_cache` ab. Wer zu spät kommt, bekommt `PathExistsException` und wartet danach ewig. Beim
Aufteilen mit `--total-shards` den zweiten Teil erst starten, wenn der erste Tests ausführt (rund
20 Sekunden später).

**Die Ersatzschrift in Widget-Tests ist etwa doppelt so breit wie Roboto.** „Läuft bei 360 dp über"
sagt damit nichts aus. `test/hilfe/schrift.dart` lädt Roboto aus dem Flutter-SDK; die Tests der neuen
Spiele laufen damit bei 130 % Schriftgröße.

### Drei stille Datenverluste (gefunden und behoben am 2026-11-13)

Alle drei verschwiegen ihren Schaden — das ist das Gemeinsame und der Grund, warum sie hier stehen.

**Der Export sicherte nur das Sichtbare.** `collection_view.dart` übergab dem Export-Knopf die
**gefilterte** Anzeigeliste. Wer einen Suchbegriff stehen hatte oder einen Ordner-Chip gesetzt hatte
und dann sicherte, bekam ohne Hinweis eine Teilsicherung. Zusätzlich gruppierte die Anzeige nur nach
Karten-ID — dieselbe Karte in zwei Ordnern wurde zu *einer* Zeile, der zweite Ordner fiel weg.
Jetzt: `CollectionExport.buildCsv` bekommt die vollständige Sammlung und gruppiert nach
`(Karten-ID, Ordner, Erkennungsart)`. Ist ein Filter aktiv, sagt eine Meldung ausdrücklich, dass
trotzdem alles gesichert wurde.

**Unbekannte Karten-IDs wurden beim Start gelöscht.** `main.dart` löste jeden gespeicherten Scan
über den Katalog auf und ließ fallen, was er nicht fand; der nächste Speichervorgang schrieb die
gekürzte Liste zurück. Ein App-Update, das eine ID ändert, hätte die betroffenen Karten unbemerkt
entfernt. Jetzt wandern sie nach `_unresolvedScans` und werden unverändert mitgeschrieben.

**Beschädigte Daten führten zum stillen Leerstart.** `CollectionStore.load()` fing jeden Lesefehler
ab und startete leer — der nächste Klick überschrieb die noch vorhandenen Rohdaten endgültig. Jetzt
wird der Rohtext unter `collection_v2_broken_<Zeitstempel>` gesichert (höchstens drei), und die
Sammlung zeigt einen unübersehbaren Hinweis.

**Dazu, gleicher Anlass:** `assets/decks.json` stand nicht in `pubspec.yaml` und landete deshalb nie
im APK. Das Laden der mitgelieferten Decks scheiterte immer still, der Deck-Tab funktionierte nur mit Netz.

---

## 8. Veröffentlichen

### Der Signaturschlüssel — vor allem anderen lesen

Android lässt ein Update nur zu, wenn es mit **demselben Schlüssel** signiert ist wie die
installierte App. Passt er nicht, bleibt nur Deinstallieren — und damit wäre die Sammlung des
Nutzers weg. Dieser Schlüssel ist das unersetzlichste Stück des Projekts.

| | |
| --- | --- |
| Arbeitskopie | `C:\Users\ArasFeyzullah\Dev\.secrets\onepiece-release.jks` |
| Herkunft | ursprünglich der Flutter-Debug-Schlüssel, erzeugt am 05.10.2026 |
| Gültig bis | **27.09.2056** |
| Alias / Passwort | `androiddebugkey` / `android` |
| **Soll-Fingerabdruck** | `CC:BD:78:F9:5F:9D:ED:20:8A:B9:6D:CC:DF:ED:50:A3:BE:70:95:E1:D6:CD:30:55:23:43:9C:F6:83:CB:04:BB` |

Der Fingerabdruck ist gegen die veröffentlichte v0.7.0 geprüft (`apksigner verify --print-certs`)
und stimmt überein — es ist nachweislich der Schlüssel aller bisherigen Releases.

Eingebunden über `android/key.properties` (nicht versioniert). **Fehlt die Keystore-Datei, bricht
der Build ab.** Das ist Absicht: Vorher stand hier `signingConfigs.getByName("debug")`, und wenn
`~/.android/debug.keystore` fehlt, erzeugt das Android-Werkzeug stillschweigend einen *neuen*
Schlüssel. Der Build läuft durch, die APK ist signiert — nur mit fremder Identität. Aufgefallen
wäre das erst auf dem Handy mit „App nicht installiert", und dann wäre es nicht mehr zu reparieren.

> ⚠️ **Geht diese Datei verloren, lässt sich die installierte App nie wieder aktualisieren.**
> Mindestens drei Kopien halten, davon eine außerhalb des Rechners (Passwortmanager als Anhang,
> verschlüsseltes Archiv auf einem Stick). Ein Backup gilt erst als bewiesen, wenn damit gebaut
> wurde und `apksigner verify --print-certs` denselben Fingerabdruck liefert.

### Versionsnummern

`android_app/pubspec.yaml` ist die einzige Quelle der Wahrheit. Build-Nummer nach der Regel
`major*10000 + minor*100 + patch` — 0.8.0 wird also `0.8.0+800`. Beim Bauen mit `--split-per-abi`
addiert Flutter `1000 × ABI`, arm64 ergibt `2800`.

**Pflicht: immer `--split-per-abi`, nie `-P force-version-code-ignoring-abi=true`.** Ein
universeller Build hätte `versionCode 800` — kleiner als die veröffentlichte `2001`, und Android
lehnt die Installation als Downgrade ab. Der Git-Tag `vX.Y.Z` muss zur pubspec-Version passen.

`package.json` trägt eine eigene Version für die Node-Datenpipeline. Die hat mit der App nichts zu
tun und wird bewusst nicht mitgezogen.

### Ablauf

```powershell
. C:\Users\<Benutzer>\Dev\.toolchain\env.ps1
cd android_app
flutter build apk --release --split-per-abi

# Signatur prüfen, BEVOR das Release entsteht
& "<toolchain>\android-sdk\build-tools\36.0.0\apksigner.bat" verify --print-certs `
  build\app\outputs\flutter-apk\app-arm64-v8a-release.apk

cd ..
gh release create v0.8.0 `
  "android_app\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk#onepiece-scanner-arm64.apk" `
  --title "v0.8.0 – …" --notes-file <datei.md>
```

Hochgeladen wird nur die **arm64**-Variante (aktuelle Handys). Der Anhang `#onepiece-scanner-arm64.apk`
benennt die Datei beim Hochladen um — `README.md` und `ANLEITUNG.md` nennen diesen Namen, und ab
der In-App-Aktualisierung sucht die App ihn.

**Reihenfolge beachten, sobald `docs/data/version.json` existiert:** erst das Release samt APK
anlegen und prüfen, dass die Adresse wirklich antwortet — **danach** die `version.json` schreiben.
Andersherum bieten alle Geräte innerhalb von Minuten ein Update an, dessen Datei es noch nicht gibt.

**Releases ausschließlich über `scripts/release.ps1`.** Das Skript prüft Version gegen pubspec,
Schlüssel, Signatur-Fingerabdruck, benennt die APK **vor** dem Hochladen um und schreibt
`version.json` erst, wenn die APK nachweislich erreichbar ist. Die `#name`-Angabe von `gh` setzt
übrigens nur das Anzeige-Etikett, nicht den Dateinamen — daran ist v0.8.0 zuerst gescheitert.

### Aktualisierung aus der App (seit v0.9.0)

```
docs/data/version.json  ──►  UpdateService.pruefen()      bei jedem Öffnen, still bei Fehlern
                              UpdateService.anbieten()     reine Entscheidung, testbar
                              UpdateService.herunterladen() .part → Länge → SHA-256 → .apk
                              AppInstaller.installieren()  ──►  InstallChannel.kt (PackageInstaller)
                                                               ◄──  InstallStatusReceiver.kt
```

| Entscheidung | Begründung |
| --- | --- |
| Versionsvergleich über **versionName** | `--split-per-abi` addiert `1000 × ABI` auf den versionCode. Ein einziger Build ohne den Schalter, und jeder Vergleich über den Code kippt |
| `version.json` im Repo statt GitHub-API | Dasselbe Muster wie Preise und Decks; die API hat 60 Anfragen/Stunde je IP, hinter Mobilfunk-NAT teilen sich viele Geräte eine IP |
| **PackageInstaller-Sitzung** statt `ACTION_VIEW` | Kein FileProvider nötig — und vor allem erfährt die App, *warum* eine Installation scheitert. `ACTION_VIEW` meldet nur „App nicht installiert", und die naheliegende Reaktion darauf ist Deinstallieren. Genau das löscht die Sammlung |
| Eigener Dialog bei `STATUS_FAILURE_CONFLICT` | Signatur oder Version passen nicht. Der Dialog sagt ausdrücklich **„nicht deinstallieren"** und bietet sofort die Sicherung an |
| Download in `.part`-Datei | Erst nach Längen- und Prüfsummenprüfung bekommt sie ihren Namen. Eine halbe APK kann nie an den Installer gehen |
| Vor der Installation `await _persist()` | Android beendet die App während der Installation; ein laufender Speichervorgang ginge verloren |
| Keine Prozessorprüfung | Es gibt nur die arm64-Fassung. Läuft die App, kann das Gerät auch die nächste ausführen |
| `mandatory` in `version.json` | Notausgang: Eine Pflicht-Aktualisierung lässt sich nicht überspringen — für den Fall, dass eine veröffentlichte Fassung Daten gefährdet |

Die Download-Tests laufen gegen einen **echten lokalen Server** (`test/update_service_test.dart`):
Umleitung wie bei GitHub, fehlende Längenangabe, Verbindungsabriss über einen rohen Socket,
falsche Prüfsumme, Abbruch. Was sich nur am Gerät prüfen lässt: der Installationsdialog, die
Berechtigung „Unbekannte Apps", der Neustart nach dem Update.

**Wichtig für den Übergang:** v0.9.0 selbst musste noch von Hand installiert werden — v0.8.0 kennt
den Updater nicht. Erst ab der darauffolgenden Version greift der Weg aus der App.

**Ende-zu-Ende geprüft am 2026-11-14** (aus Sicht des Handys): `version.json` über
`raw.githubusercontent.com` abgerufen, die darin genannte APK heruntergeladen — Größe und SHA-256
stimmen exakt mit `version.json` überein, Signatur-Fingerabdruck wie alle bisherigen Releases.
Was noch aussteht, ist nur am Gerät prüfbar: der erste echte Update-Vorgang von v0.9.0 auf v0.10.0.

### Automatik auf GitHub

| Workflow | Wann | Was |
| --- | --- | --- |
| `update-prices.yml` | täglich 04:41 UTC | Cardmarket-Preise -> `docs/data/prices.json` |
| `update-decks.yml` | täglich 04:17 UTC | Turnierdecks -> `docs/data/decks.json`, Limitless -> `docs/data/meta.json` und `limitless-archiv.json`. Fällt eine Quelle aus, wird die andere trotzdem aktualisiert; der Lauf endet dann rot |

| `update-spiele.yml` | täglich 05:17 UTC | Magic, Pokémon, Lorcana, Fusion World, Final Fantasy -> Branch `daten` (ein Commit, wird ersetzt). Endet rot, wenn eine Quelle ausfiel; veröffentlicht wird trotzdem |

Die ersten beiden committen nur bei echten Änderungen. Alle brauchen den `workflow`-Zugriff am GitHub-Token —
ohne den lassen sich die Dateien unter `.github/workflows/` nicht hochladen
(`gh auth refresh -h github.com -s workflow`).

Die App lädt die Dateien direkt von `raw.githubusercontent.com`. Ändert sich der Repository-Pfad,
müssen die Adressen in `price_store.dart`, `card_versions.dart`, `deck_model.dart`, `meta_model.dart`, `spiel_daten.dart` und
`PreisAlarmSpiele.kt` angepasst werden.

---

## 9. Was als Nächstes anstünde

**Offen, weil nur am echten Gerät prüfbar:**
- Trifft die Artwork-Erkennung unter Zimmerlicht? Getestet ist sie an 150 Karten, aber mit
  Katalogbildern statt Kamerafotos.
- Ist die Erkennung im Alltag schnell genug, oder nervt die doppelte Bestätigung?
- Stimmen die Preise gegen den echten Markt?
- Öffnet „Angebote aus Deutschland" (v0.16.1) die Produktseite ohne Anmeldung und mit Filter?
  Prüfliste am Ende von Abschnitt 3, „Angebote auf Cardmarket".

- v0.17.0: Verdeckt die Leiste „zuletzt gescannt" beim Scannen etwas? Ist die Auswahl per langem
  Druck flüssig, auch bei mehreren Hundert Karten? Öffnen sich EGMAN, OPlayTCG und TCG Matchmaking
  im Browser-Tab?

- v0.18.0: Wie zuverlässig liest die Kamera bei **Magic** die kleine Zeile unten links und bei **Pokémon**
  die Nummer, auch auf glänzenden Karten? Liegen die markierten Felder im Rahmen an der richtigen
  Stelle? Wie lange dauert das erste Laden von Magic im Mobilfunk, und wie flüssig ist die Suche in
  103.854 Drucken? Ist die One-Piece-Sammlung nach dem Update vollständig da?

- v0.19.0: Schaltet die Lampe auf dem Handy, und spiegelt sie auf Foils zu stark? Liest die Kamera die
  kleine Nummer von **Final Fantasy**? Im Emulator nicht prüfbar, dort gibt es weder Lampe noch echte
  Karten. Fühlt sich der Scanner schneller an?

- v0.20.0: Liest die Kamera bei Magic, Pokémon und Lorcana das Sprachkürzel oft genug, oder steht meist nur
  die Vorgabe da? Kommt die verschickte Tauschliste in WhatsApp gut lesbar an? Nimmt TCGPowerTools die
  Datei mit Sprache und Zustand an?

- v0.21.0: Kommt die Mitteilung zum Zielpreis auch im Energiesparmodus? Klappt die Ordnerwahl auf einer
  SD-Karte und in einem Cloud-Ordner? Geprüft ist beides nur im Emulator mit einem Ordner im Gerätespeicher.

- v0.22.0: Geht das Eintragen einer Partie zwischen zwei Runden schnell genug von der Hand? Passen die
  Vorschläge für Gegner?

- v0.23.0: Lässt sich ein Spiel am Griff gut ziehen? Startet die Kamera schnell genug, wenn man erst auf
  „Scannen" tippt?

- v0.24.0: Stört der Update-Hinweis beim Öffnen, oder kommt er im richtigen Moment? Bleibt das Handy mit einer
  sehr großen Sammlung flüssig? Gemessen ist das nur auf dem PC und im Emulator.

**Offen seit v0.19.0:**
- **Final Fantasy** hat keine freie Quelle mit Ranglisten, die Sperrliste prüft die App nicht, und Full
  Art erkennt sie nicht von selbst.

**Offen seit v0.18.0:**
- **Lorcana** hat keine aktuellen freien Turnierdaten, **Fusion World** gar keine Rangliste. Mit
  Erlaubnis eines Betreibers kämen sie als weitere Quelle in `lauf.js`.
- **Dragon Ball Super Masters** (das ältere Spiel) fehlt. Cardmarket führt beide zusammen, die Karten
  müssten aus einer eigenen Quelle kommen.
- Bild-Fingerabdrücke wie bei One Piece gibt es für die neuen Spiele nicht. Bei Fusion World würden sie
  die Parallelen unterscheiden, bei alten Magic-Karten die Ausgabe.
- Japanische Pokémon-Karten und Sideboards (Magic) fehlen.

**Offen seit v0.17.0:**
- Erlaubnis der drei Meta-Seiten anfragen (Abschnitt 6). Mit einer Zusage kämen ihre Ranglisten als
  weitere `MetaQuelle` in die App.
- Die Namen neuer Leader in `meta.json` füllen sich erst mit neuen Turnieren: Das Archiv entstand,
  bevor sie gespeichert wurden.

**Offen seit v0.16.1:**
- Ausgaben ohne belegten Pfad: 7005 „Starter Deck: Baroque Works" (17 automatische Versionen,
  neu mit ST-38), 6645 „Starter Deck: Yellow Eustass ‚Captain' Kid" (15 automatische
  Versionen, drei Suchen ohne Produkt-Adresse), 6770 „Set Sail Deck Set" (2). Dazu Adressen, die
  noch keiner Ausgabe sicher zuzuordnen waren: `Awakening-of-the-New-Era-Japanese`,
  `One-Piece-Products`, `Premium-Bandai-Products-Asia-Region-Legal`,
  `Special-Tournament-Promos-Japanese`, `Promos-Awakening-of-the-New-Era`,
  `Promos-The-Time-of-Battle`, `Starter-Deck-EX-Luffy-Ace-Asia-Region-Legal`,
  `Starter-Deck-Smoker-Non-English`. Mit zwei weiteren Produkt-Adressen je Pfad entscheidet das
  Werkzeug (`node scripts/cardmarket-adressen.js <Adresse> …`).
- **Neues Set:** Seine Ausgabe braucht eine Tabellenzeile, sonst öffnet der Knopf nur die
  Versions-Übersicht. Eine Produkt-Adresse aus der Suche (`site:cardmarket.com <Set-Name>`)
  genügt meist; der tägliche Lauf nennt die Ausgaben ohne Pfad.

**Erledigt aus der Nutzerwunsch-Recherche (Stand 2026-11-14):** Import (v0.8.0), Aktualisierung
aus der App (v0.9.0), Übersicht mit Wert- und Preisverlauf und Set-Vervollständigung (v0.10.0),
Wunschliste (v0.11.0), eigene Decks mit Regelprüfung (v0.12.0).

**Erledigt auf Nutzerwunsch:** Cardmarket-Versionen wählen (v0.13.0), Karte von Hand suchen
(v0.14.0), Reiter „Karten", Export für Cardmarket, Preisänderungen und Preisalarm (v0.15.0),
Angebote aus Deutschland je Karte (v0.16.0, Produktseite statt Anmeldung seit v0.16.1), Verlauf
gelöschter Karten, Mehrfachauswahl, Plus für weitere Exemplare und Meta mit wählbarer Quelle
(v0.17.0), Magic, Pokémon, Lorcana und Dragon Ball mit Spielauswahl beim Start (v0.18.0), Final Fantasy, Lampe,
Logos auf der Startseite und schnelleres Scannen (v0.19.0), Sprache und Zustand je Exemplar und
Tauschliste (v0.20.0), automatische Sicherung in einen gewählten Ordner und Zielpreis je Karte (v0.21.0),
Master-Set und Spielprotokoll je Deck (v0.22.0), Karten zwischen Ordnern verschieben, Start in der Sammlung,
Spiele sortieren und ausblenden (v0.23.0), Karten in Ordner und Decks kopieren, Hinweis auf Updates beim Öffnen,
Listen ohne Obergrenze und Export nach Seltenheit (v0.24.0).

**Fragerunde vom 2026-12-27:** Alles Freigegebene ist gebaut. Zurückgestellt hat der Nutzer Kaufpreis und
Gewinn, abgelehnt mehrere Karten auf einmal scannen.

**Offen seit v0.15.0:**
- Preisverlauf je Cardmarket-Version archivieren. Dann könnten Preisänderungen und Wertverlauf
  auch Karten mit eigener Versionswahl zeigen — heute fehlen sie dort (der Alarm prüft sie).
- `npm test` scheitert an „über 95 % der Karten haben einen Preis": Seit alle Motive im Katalog
  stehen (v0.13), sind es 93 % — 355 der 357 Karten ohne Preis sind Alternativ-Motive ohne
  eigenes Cardmarket-Produkt. Die Prüfung sollte auf Normalversionen zielen. Sie liest übrigens
  die lokale `data/cards.normalized.json`, nicht den Stand im Repo.

**Naheliegende Erweiterungen:**
- Bildvergleich an echten Kamerafotos nachmessen (bisher nur simuliertes Rauschen, siehe Abschnitt 4)
- Bandai-Quelle regelmäßig aktualisieren: Neue Sets kommen erst mit einer neuen App-Version in den
  Katalog (Preise und Versionen dagegen täglich)
- Version je Exemplar statt je Karte: Heute gilt eine gewählte Cardmarket-Version für alle
  Exemplare derselben Karte; wer eine englische und eine asiatische hat, kann das nicht abbilden
- Sperrliste in die Deckprüfung (bräuchte eine gepflegte Datenquelle)
- Die Web-Version nachziehen — sie steht auf dem Stand vor den Tabs

**Bewusst nicht gemacht:**
- Mehrere Karten gleichzeitig scannen (Binderseite) — vom Nutzer abgelehnt; die Stärke der App ist
  Treffsicherheit
- Web-Version aktuell halten (vom Nutzer als nicht benötigt eingestuft)
- Play-Store-Veröffentlichung (bräuchte Signaturschlüssel, Datenschutzerklärung, Bildrechte-Klärung)
