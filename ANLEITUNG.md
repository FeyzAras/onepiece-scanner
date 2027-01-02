# Anleitung — TCG Scanner

## 1. App installieren (Android)

### ⬇️ [**onepiece-scanner-arm64.apk herunterladen**](https://github.com/FeyzAras/onepiece-scanner/releases/latest/download/onepiece-scanner-arm64.apk)

1. Den Link oben **auf dem Handy** antippen. Er zeigt immer auf die neueste Fassung — kein Umweg
   über die Release-Seite, kein Suchen unter „Assets". Chrome fragt, ob die Datei heruntergeladen
   werden darf → **bestätigen**.
2. Die heruntergeladene Datei öffnen (Benachrichtigung antippen oder in „Downloads").
3. Android fragt: *„Aus dieser Quelle dürfen keine unbekannten Apps installiert werden"* →
   **Einstellungen** antippen → **„Aus dieser Quelle zulassen"** aktivieren → zurück → **Installieren**.
4. Play Protect warnt eventuell vor einem unbekannten Entwickler → **Trotzdem installieren**.
5. Beim ersten Start fragt die App nach der **Kamera-Berechtigung** → **Zulassen**.

> `arm64` ist die richtige Variante für aktuelle Handys, auch für das Samsung S24.
>
> **Eine neue Version legt sich einfach über die alte — die Sammlung bleibt erhalten.**
> Vorher deinstallieren würde sie löschen; das ist nicht nötig.

Alle Fassungen samt Änderungsnotizen:
[github.com/FeyzAras/onepiece-scanner/releases](https://github.com/FeyzAras/onepiece-scanner/releases)

> Die App ist mit einem Entwickler-Schlüssel signiert, nicht über den Play Store verteilt. Deshalb
> die Rückfrage von Android — das ist normal bei selbst gebauten Apps.

### Aktualisieren — ab Version 0.9.0 aus der App heraus

Bei jedem Öffnen sieht die App nach, ob es eine neue Version gibt (bis Version 0.23 höchstens einmal am
Tag). Ist eine da, zeigt sie gleich, was neu ist. Mit **Später** ist bis zum nächsten Öffnen Ruhe. Bist du
schon beim Scannen oder auf einer anderen Seite, unterbricht sie dich nicht: Dann steht nur unten über der
Leiste **„Version … ist da"**, zum Antippen, wenn es dir passt.

1. **Jetzt aktualisieren** antippen.
2. **Nur beim allerersten Mal:** Android muss erlauben, dass diese App Updates installieren darf.
   Die App führt dich hin → **„Aus dieser Quelle zulassen"** einschalten → zurück. Danach geht es
   von selbst weiter.
3. Die neue Version wird heruntergeladen, mit Fortschrittsanzeige. Abbrechen geht jederzeit.
4. Android fragt **„Aktualisieren?"** → bestätigen. Die App schließt sich kurz und startet in der
   neuen Version. **Die Sammlung bleibt erhalten.**

Gezielt nachsehen: Sammlung → **⋮** oben rechts → **Nach Update suchen**. Dort steht auch die
installierte Version.

> ⚠️ **Falls die App meldet, dass Android das Update ablehnt: nicht deinstallieren.** Damit wäre
> die Sammlung weg (außer du nutzt die [automatische Sicherung](#automatische-sicherung-ab-version-0210)). Die bisherige Version läuft normal weiter. Im selben Dialog lässt sich die
> Sammlung sofort sichern — danach den Fehler melden.

Wer ein Update nicht will, tippt **„Diese Version überspringen"** — dann fragt die App erst bei der
nächsten Version wieder.

**Es gibt keine Internetpflicht:** Die Erkennung läuft auf dem Handy. Die Karten von One Piece liegen in
der App, die der anderen Spiele lädt sie beim ersten Öffnen einmal herunter. Danach braucht es
Internet nur noch für Kartenbilder, neue Preise und Ranglisten.

### Das Spiel wählen (ab Version 0.18.0)

Beim Start fragt die App, welches Spiel du öffnen willst: **One Piece**, **Magic**, **Pokémon**,
**Lorcana**, **Dragon Ball** (Fusion World) oder **Final Fantasy** (ab Version 0.19.0). Darunter steht, wie viele Karten du davon hast. Die App
heißt auf dem Handy seitdem **TCG Scanner**.

- Jedes Spiel hat seine **eigene Sammlung** mit eigenen Ordnern, Wunschliste, Decks und Preisalarm.
  **Deine One-Piece-Sammlung ist unverändert da.**
- **Beim ersten Öffnen** lädt die App die Karten des Spiels: Magic 4,7 MB, die anderen unter 0,5 MB.
- **Zurück zur Auswahl:** die oberste Zeile mit dem Namen des Spiels antippen (**Spiel wechseln**).

**Du spielst nur eins oder drei davon? (ab Version 0.23.0)** Auf der Startseite oben rechts auf **Anpassen**
tippen:

- **Sortieren:** ein Spiel am Griff links nach oben oder unten ziehen.
- **Ausblenden:** den Schalter rechts ausschalten. Dabei geht nichts verloren: Sammlung, Sicherung und
  Preisalarm laufen weiter, und du blendest das Spiel an derselben Stelle wieder ein.
- **Nur noch ein Spiel übrig?** Dann öffnet die App es beim Start direkt. Über **Spiel wechseln** kommst du
  auf die Startseite, zum Beispiel zum Anpassen oder zur automatischen Sicherung.

Jedes Spiel öffnet sich mit deiner **Sammlung** (bis Version 0.22 mit dem Scanner). Sonst ist innerhalb
eines Spiels alles wie gewohnt: Scannen, Sammlung, Karten, Übersicht, Decks. Was bei den
neuen Spielen anders ist, steht unter [Die anderen Spiele](#4-die-anderen-spiele-ab-version-0180).

---

## 2. Scannen

So läuft es ab (am Beispiel One Piece):

1. Unten auf **Scannen** tippen — die Kamera startet und **scannt sofort von allein**. Kein Auslöser nötig.
2. Karte so halten, dass sie **im goldenen Rahmen** liegt. **Wichtig: Die Kartennummer unten
   rechts (z. B. `OP07-055`) muss lesbar sein** — im Rahmen ist die Stelle markiert.
3. Die App liest die Nummer und muss sie **zweimal bestätigen**, bevor sie die Karte übernimmt.
   Währenddessen steht unten „Prüfe OP07-055 …".
4. Sobald bestätigt:
   - kurzes **Vibrieren**
   - grüne Meldung oben: **✓ Kartenname · Nummer**
   - Miniaturbild erscheint unten im Streifen
5. Nächste Karte davor halten. Solange dieselbe Karte liegen bleibt, wird sie **nicht noch einmal**
   eingetragen — unten steht dann „Schon drin". Nimmst du sie weg und hältst nach ein paar Sekunden
   wieder eine davor, zählt sie als weiteres Exemplar.

**Zu dunkel?** Oben rechts schaltet das **Taschenlampen-Symbol** die Lampe des Handys ein und wieder aus
(ab Version 0.19.0). Auf glänzenden Karten kann sie spiegeln, dann die Karte leicht kippen. Verlässt du die
App, geht sie aus.

**Mehrere gleiche Karten?** Einmal scannen genügt. Unten erscheint die zuletzt gescannte Karte mit
**−**, der Anzahl und **+**: Jedes Tippen auf **+** legt ein weiteres Exemplar in denselben Ordner
(ab Version 0.17.0). Bei einer falsch erkannten Karte nimmt **−** (beim letzten Exemplar der
Papierkorb) sie gleich wieder heraus. Mit **✕** blendest du die Leiste aus, beim nächsten Scan ist
sie wieder da.

**Welche Sprache, welcher Zustand?** Unten links steht **Neue Karten** (ab Version 0.20.0). Tippe darauf
und stelle ein, was du gerade scannst, etwa „Deutsch · NM". Das gilt für jede neue Karte, bis du es
änderst, und für jedes Spiel getrennt. Weicht eine einzelne Karte ab, tippst du in der Leiste der zuletzt
gescannten Karte auf die Zeile mit Sprache und Zustand. Mehr dazu unter
[Sprache und Zustand](#sprache-und-zustand-ab-version-0200).

Die Kamera läuft nur, solange der Reiter **Scannen** offen ist. Wechselst du in die Sammlung, geht
sie aus — bis Version 0.12 lief sie weiter und konnte dabei unbemerkt Karten aufnehmen, die gerade
im Bild lagen.

Erkannt werden alle Motive einer Nummer — seit Version 0.14.0 auch SP-Karten wie die
OP17-040 aus dem OP-18-Display. Lässt sich eine Karte gar nicht scannen, tippe oben rechts auf die
**Lupe** und suche sie per Name (siehe [Karte von Hand hinzufügen](#karte-von-hand-hinzufügen-ab-version-0140)).

### Warum die Kartennummer, nicht der Name?

Der Kartenname allein reicht nicht aus. Viele Karten heißen gleich, und Namen anderer Karten
stehen im Effekttext — beim Scannen von „Snake Dance" wurden so reihum „Gina" und „Portgas.D.Ace"
erkannt. Die aufgedruckte Nummer ist dagegen eindeutig.

Deshalb gilt: **Ohne lesbare Nummer wird nichts übernommen.** Erkennt die App nur den Namen, zeigt
sie einen Hinweis („… erkannt – Kartennummer unten rechts ins Bild halten"), trägt aber nichts ein.

### Und wenn zwei Karten dieselbe Nummer haben?

Das kommt oft vor: Zu über 1.000 Kartennummern gibt es **mehrere Motive** — normales Artwork,
Parallelen, Nachdrucke in späteren Produkten. Nummer und Name sind identisch, nur das Bild
unterscheidet sich.

Die App vergleicht deshalb zusätzlich das Kamerabild mit allen Motiven der Nummer: Für jedes
Kartenbild ist ein Bild-Fingerabdruck hinterlegt, die App berechnet denselben aus dem Kamerabild
und nimmt das ähnlichste Motiv. Ist sie sich nicht sicher, nimmt sie die Normalversion — ein
falsches Motiv wählt sie praktisch nie. Liegt sie daneben, tippst du in den Kartendetails unter
**Motiv** auf das richtige Bild.

Ein **Nachdruck mit demselben Bild** (etwa aus „The Best") sieht genauso aus wie die
Normalversion; die App trägt dann die Normalversion ein. Aus welcher Ausgabe deine Karte stammt,
wählst du in den Kartendetails unter „Welche Version hast du?".

**Der runde Knopf unten ist kein Auslöser**, sondern Pause/Weiter. Nützlich, wenn du kurz etwas
anderes machst und nicht willst, dass die App im Hintergrund weiter Karten einsammelt.

### Damit die Erkennung gut funktioniert
- **Licht**: gleichmäßig, nicht direkt von oben, bei Bedarf mit der Lampe — Spiegelungen auf Folienkarten sind der häufigste Grund für Fehlversuche.
- **Abstand**: Karte den Rahmen gut ausfüllen lassen.
- **Ruhig halten**: ca. eine halbe Sekunde, die App wertet mehrmals pro Sekunde aus.
- **Gerade halten**: stark schräge Winkel erschweren das Lesen der Kartennummer.

---

## 3. Die Liste

Die App hat unten fünf Reiter: **Scannen**, **Sammlung**, **Karten**, **Übersicht** und **Decks**.

### Ordner

Oben im Scannen-Tab steht, in welchen Ordner gescannt wird. Antippen öffnet die Ordnerverwaltung:
wechseln, neue anlegen, löschen. **Neu gescannte Karten landen immer im ausgewählten Ordner.**

**Karten in einen anderen Ordner verschieben (ab Version 0.23.0) oder kopieren (ab Version 0.24.0):**

- **Mehrere auf einmal:** in der Sammlung eine Karte gedrückt halten (oder **Auswählen**), weitere antippen,
  dann unten **Verschieben** oder **Kopieren** und den Ordner antippen. **In einen neuen Ordner** legt ihn
  gleich mit an.
- **Eine Karte:** antippen. Unter der Anzahl steht, in welchem Ordner sie liegt, daneben **Verschieben** und
  **Kopieren**.

Hast du eine Karte mehrfach, fragt die App, wie viele gehen sollen, getrennt nach Sprache und Zustand.
Beides bleibt an der Karte. Vertippt? Die Meldung danach hat ein paar Sekunden lang **Rückgängig**.
Verschieben und Kopieren gehen innerhalb eines Spiels, denn jedes Spiel hat seine eigene Sammlung.

**Beim Kopieren fragt die App, wie gezählt werden soll:**

| Antwort | Was passiert |
| --- | --- |
| **Nur einmal zählen** | Es ist dieselbe Karte, sie steht nur in beiden Ordnern. Anzahl und Wert deiner Sammlung bleiben gleich. Auf dem Bild steht dann **🔗** |
| **Als weitere Karte zählen** | Du hast wirklich noch eine. Sie kommt als neues Exemplar in den anderen Ordner und zählt mit |

Eine Karte mit 🔗 nimmst du in ihren Details mit **✕** aus einem der Ordner heraus, im anderen bleibt sie.
Auch wenn du sie aus einem Ordner entfernst oder den Ordner löschst, bleibt sie im anderen. Entfernst du sie
unter „Alle Ordner", geht sie ganz.

### Sammlung

Kartengitter mit Bild, Name, Nummer und Preis.

| Element | Bedeutung |
| --- | --- |
| **×3** rote Ecke | So oft hast du diese Karte gescannt. Der Preis darunter ist der Gesamtwert aller Exemplare |
| **Suchfeld** | Durchsucht Name, Kartennummer, Set, Kartentyp und Produkt — „op18" findet also auch die SP-Karten aus dem OP-18-Display |
| **Ordner-Knöpfe** | Auf einen Ordner einschränken oder „Alle Ordner" |
| **Sortierung** | Zuletzt gescannt, Name, Set (OP13, OP14, OP17 …) oder Preis |
| **Preisänderungen** | Welche deiner Karten teurer oder günstiger wurden, und der Preisalarm (siehe [Preisänderungen](#welche-karten-teurer-oder-günstiger-wurden-ab-version-0150)) |
| **Exportieren** | Sammlung oder einen Ordner als Datei speichern — für Cardmarket, Excel oder als Sicherung |
| **Auswählen** | Mehrere Karten markieren: in einen anderen Ordner [verschieben oder kopieren](#ordner), auf die Tauschliste setzen, Sprache und Zustand eintragen oder entfernen (siehe [unten](#mehrere-karten-entfernen-und-zurückholen-ab-version-0170)) |
| **Tauschliste** | Deine Karten zum Tauschen, mit Wert (siehe [Tauschliste](#tauschliste-ab-version-0200)). Der Knopf erscheint, sobald eine Karte darauf steht; über **⋮** kommst du immer hin |
| **⇄** auf dem Bild | Mindestens ein Exemplar steht auf der Tauschliste |
| **🔗** auf dem Bild | Dieselbe Karte steht in mehreren [Ordnern](#ordner) und zählt nur einmal (ab Version 0.24.0) |
| **Gelöscht** | Der Verlauf der entfernten Karten, mit Zurückholen |

Auf eine Karte tippen öffnet die Details: Preis mit Stand, Effekttext, Anzahl zum Ändern mit
**−** und **+** — und, wenn es die
Nummer mehrfach gibt, **alle Motive und alle Cardmarket-Versionen zum Auswählen** (siehe
[Welche Version hast du?](#welche-version-hast-du-ab-version-0130)). **Angebote aus Deutschland**
öffnet die Cardmarket-Seite deiner Version, nur mit Verkäufern aus Deutschland (siehe
[Angebote aus Deutschland](#angebote-aus-deutschland-ansehen-ab-version-0160)). Auf das Bild
tippen zeigt es im **Vollbild**, dort lässt es sich mit zwei Fingern vergrößern.

### Sprache und Zustand (ab Version 0.20.0)

Jedes Exemplar kann eine eigene Sprache und einen eigenen Zustand haben. Beides ist freiwillig. Karten von
früher haben keine Angabe, bis du eine einträgst.

| Wo | Was |
| --- | --- |
| Scannen, **Neue Karten** unten links | Vorgabe für alles, was du ab jetzt scannst oder von Hand hinzufügst |
| Scannen, Leiste der zuletzt gescannten Karte | Nur diese Karte ändern, samt der mit **+** dazugelegten |
| Sammlung → eine Karte antippen | Gleiche Exemplare stehen in einer Zeile, etwa „2× Deutsch · NM". Antippen ändert sie; mit **−** und **+** stellst du ein, für wie viele |
| Sammlung → **Auswählen** → **Sprache, Zustand** | Viele Karten auf einmal. Was du nicht antippst, bleibt bei jeder Karte, wie es ist |

**Die Zustände** sind die von Cardmarket: MT (Mint), NM (Near Mint), EX (Excellent), GD (Good), LP (Light
Played), PL (Played), PO (Poor). Beim Antippen steht darunter, was die Stufe bedeutet.

**Liest der Scanner die Sprache selbst?** Bei Magic, Pokémon und Lorcana ja, wenn das Kürzel neben der
Nummer lesbar ist („DE", „EN") oder der deutsche Name dasteht. Das geht dann vor deine Vorgabe. Bei One
Piece, Dragon Ball und Final Fantasy steht keine Sprache auf der Karte, dort gilt deine Vorgabe.

**Beim Preis ändert sich nichts:** Die App zeigt den Trendpreis von Cardmarket, und der unterscheidet
weder Sprache noch Zustand. Eine stark bespielte Karte ist also weniger wert, als dort steht. Hast du bei
One Piece eine japanische Karte, führt Cardmarket sie oft als eigene Version. Die Kartendetails weisen
dich darauf hin.

### Tauschliste (ab Version 0.20.0)

**Karten auf die Liste setzen:** In den Kartendetails auf **⇄** tippen, oder in der Sammlung mehrere
**auswählen** und dann **Zum Tauschen**. Bei mehreren Exemplaren fragt die App, wie viele du hergeben
willst. Die Karten bleiben dabei in deiner Sammlung und in ihrem Ordner.

**Verschicken:** Die Tauschliste öffnen (Knopf in der Sammlung oder **⋮ → Tauschliste**) und auf **Liste
verschicken** tippen, dann etwa WhatsApp wählen. Verschickt wird ein Text, eine Zeile je Karte:

    2× Nami (OP01-016) · Deutsch · NM – je 0,80 €

Das Symbol oben rechts kopiert denselben Text.

**Getauscht?** Auf der Tauschliste antippen, was weggeht. Unten steht der Wert zusammen, gut zum
Vergleichen beim Tauschen. **Getauscht** nimmt die Karten aus deiner Sammlung. Sie stehen danach unter
**Gelöschte Karten**, und die Meldung hat ein paar Sekunden lang **Rückgängig**. Soll eine Karte nur von
der Liste, aber in der Sammlung bleiben: **Von der Liste**.

### Mehrere Karten entfernen und zurückholen (ab Version 0.17.0)

**Mehrere auf einmal entfernen:** In der Sammlung eine Karte **gedrückt halten** (oder auf
**Auswählen** tippen), dann weitere antippen. **Alle** nimmt alles, was gerade zu sehen ist — also
zuerst suchen oder einen Ordner wählen, dann „Alle". Unten auf **Karten entfernen** tippen. Vor dem
Entfernen zeigt die App, was gehen soll; bei mehreren Exemplaren stellst du mit **−** und **+** ein,
wie viele davon. Ist ein Ordner gewählt, gehen nur die Exemplare aus diesem Ordner.

**Vertippt?** Die Meldung danach hat ein paar Sekunden lang den Knopf **Rückgängig**.

**Gelöschte Karten:** Alles, was du entfernst, steht danach unter **Gelöscht** (oder ⋮ →
**Gelöschte Karten**), nach Zeitpunkt gruppiert — auch einzelne Karten, falsch gescannte und die
Karten eines gelöschten Ordners. Der Pfeil holt eine Karte zurück, **Alle zurückholen** die ganze
Gruppe. Sie kommen in ihren alten Ordner; gibt es ihn nicht mehr, legt die App ihn neu an. Der
Verlauf merkt sich die letzten 10.000 Karten (bis Version 0.23 waren es 1.000) und steckt in der Sicherung mit drin. Karten, die du vor
Version 0.17.0 entfernt hast, stehen nicht darin.

### Decks und Meta

Oben schaltest du um zwischen **Meta** (was gerade stark ist, gleich hier beschrieben) und
**Meine Decks** (selbst bauen, siehe [Eigene Decks](#eigene-decks-ab-version-0120)).

**Die Quelle wählen.** Ganz oben steht, woher die Rangliste kommt. Antippen zeigt alle Quellen:

| Quelle | Wo | Was du siehst |
| --- | --- | --- |
| **Limitless** | in der App | Rangliste nach **Siegquote** aus Online-Turnieren, mit der Bilanz gegen die häufigsten Gegner |
| **OnePieceTopDecks** | in der App | Rangliste nach **Platzierungen** aus Turnieren vor Ort, englisch oder japanisch |
| **EGMAN**, **OPlayTCG**, **TCG Matchmaking** | im Browser | Die Seiten selbst. EGMAN öffnet gleich die Turniere des gewählten Sets |

Die drei letzten Seiten lassen Apps nicht an ihre Daten. Deshalb öffnen sie sich als Browser-Tab
über der App — mit „Zurück" bist du wieder hier.

**Drei Ansichten:**

| Ansicht | Inhalt |
| --- | --- |
| **Tierlist** | Die Leader in Stufen von **S** (stärkste) bis **D**, mit Platz. Antippen zeigt Bilanz, Gegner und Decklisten |
| **Decks** | Einzelne Decklisten des Sets, die des besten Leaders zuerst |
| **Turniere** | Die Turniere des Sets, neueste zuerst. Antippen zeigt die besten Plätze |

**Sortieren.** Voreingestellt ist **Rangliste – beste zuerst**: Oben steht immer das Stärkste, egal
ob du die Karten hast. **Karten vorhanden, dann Rangliste** dreht das um: zuerst, was du komplett
bauen kannst, dann mindestens 80 %, mindestens die Hälfte und so weiter — innerhalb jeder Gruppe die
besten zuerst. Der Platz (#1, #2 …) bleibt dabei immer der aus der Rangliste. Außerdem: am meisten
gespielt, Turniersiege, A–Z; bei den Decks auch die neuesten zuerst.

**Eingrenzen** lässt sich nach Set (voreingestellt das aktuelle), nach einem Leader, nach Farbe und
danach, wie viel du besitzt. Das Suchfeld findet auch Deck-, Spieler- und Turniernamen. Das
**ⓘ** erklärt, wie die Rangliste entsteht und wo die Stufen S bis D liegen — die legt die App selbst
fest, sie stammen nicht von den Seiten.

Für jedes Deck zeigt ein Balken, **wie viele Karten davon du schon besitzt.** Antippen zeigt die
vollständige Deckliste, Karte für Karte mit „2/4" — also wie viele du hast und wie viele das Deck
braucht. Grün heißt vollständig. Darunter: **„Als eigenes Deck übernehmen"** (eine Kopie zum
Umbauen) und **„Fehlende Karten auf die Wunschliste"**. Steht „Liste aus OP17" dabei, gibt es zu
diesem Leader aus dem aktuellen Set noch keine veröffentlichte Liste.

Die Decklisten stammen immer von onepiecetopdecks.com, auch bei der Quelle Limitless: rund 5.500
Listen aus allen Sets von OP01 bis OP18, aus dem neuesten Set bis zu 25 je Deck-Typ, sonst fünf. Die
App holt sich neue Daten selbst, eine neue App-Version ist dafür nicht nötig.

### Automatische Sicherung (ab Version 0.21.0)

Die App legt deine Sammlungen als Datei in einen Ordner, den du auswählst. Ein Konto brauchst du nicht.

**Einschalten:** auf der Startseite ganz unten **Automatische Sicherung** antippen (oder in der Sammlung
**⋮ → Automatische Sicherung**), dann **Ordner auswählen**. Im Auswahlfenster von Android einen Ordner
öffnen, unten auf **Diesen Ordner verwenden** und danach auf **Zulassen** tippen.

> Die oberste Ebene des Speichers und „Download" selbst sperrt Android für alle Apps. Nimm einen
> Unterordner, etwa in „Documents", oder lege im Auswahlfenster einen neuen an.

**Danach geht es von selbst:** Sobald du die App verlässt oder das Spiel wechselst, schreibt sie für jedes
Spiel, in dem sich etwas geändert hat, eine Datei. Darin steckt alles: Karten mit Sprache und Zustand,
Ordner, Wunschliste, eigene Decks, Zielpreise und der Verlauf der gelöschten Karten. Auf der Startseite
steht, wann zuletzt gesichert wurde. Klappt es einmal nicht, etwa weil der Ordner gelöscht wurde, wird die
Kachel rot und sagt, was los ist.

**Wie viele Dateien werden das?** Je Spiel bleibt die neueste Datei der letzten sieben Tage, an denen sich
etwas geändert hat, dazu eine je Monat für zwölf Monate. Ältere löscht die App. Andere Dateien im Ordner
rührt sie nicht an.

**Zurückholen:** auf derselben Seite unter **Sicherungen im Ordner** auf **Zurückholen** tippen. Die App
zeigt vorher, was in der Datei steckt und was sie ersetzt. Rückgängig geht es danach in der Sammlung über
das Symbol **Liste einlesen**.

**Neues Handy oder App neu installiert?** Die App installieren, unter **Automatische Sicherung** den Ordner
mit den alten Dateien auswählen und jedes Spiel zurückholen. Nicht in der Sicherung sind die Einstellungen
des Preisalarms: Den schaltest du neu ein. Für Zielpreise fragt die Seite **Preisänderungen** nach der
Erlaubnis für Mitteilungen.

> ⚠️ **Ein Ordner im Handy hilft nicht, wenn das Handy weg ist.** Dafür brauchst du eine SD-Karte oder einen
> Ordner, den eine Cloud-App abgleicht.

### Exportieren und sichern (ab Version 0.15.0)

In der Sammlung unter dem Kopf auf **Exportieren** tippen. Oben wählst du **was**: die ganze
Sammlung oder einen einzelnen Ordner (die Knöpfe zeigen, wie viele Karten jeweils drin sind).
Darunter **die Reihenfolge** (ab Version 0.24.0): **Nach Seltenheit** stellt die seltensten Karten nach oben,
innerhalb einer Seltenheit nach Set und Nummer. **Nach Set** ist die Ordnung von früher. Und **das Format**:

| Format | Wofür |
| --- | --- |
| **Cardmarket-Datei (CSV)** | Eine Zeile je Cardmarket-Version, mit deren Produktnummer, Anzahl, Zustand, Sprache und Trendpreis. Karten ohne Angabe gelten als NM und englisch. Für den Bestands-Upload über TCGPowerTools — und die App liest sie selbst wieder ein, samt deiner Versionswahl |
| **Cardmarket-Wunschliste (Text)** | Zeilen wie `4x Nami OP01-016`. Auf Cardmarket unter **Wants** in eine Liste einfügen. Das Kopiersymbol legt sie gleich in die Zwischenablage |
| **Tabelle für Excel (CSV)** | Alle Spalten auf Deutsch. Öffnet in Excel direkt richtig — Semikolon als Trennzeichen, Komma als Dezimalzeichen, kein Importdialog. Die Überschriften stehen in der ersten Zeile: **Daten → Filtern** antippen, und du filterst zum Beispiel nach Seltenheit |
| **Sicherung (JSON)** | **Die Sicherung von Hand**: Sammlung, Ordner, Wunschliste, Decks, Zielpreise. Nur diese Datei stellt alles verlustfrei wieder her. Sie enthält immer die ganze Sammlung |

**Speichern** legt die Datei in den Ordner **„Download"** des Handys — die Meldung danach hat einen
Knopf **Öffnen**. **Teilen** schickt sie an eine andere App (Drive, Mail, Messenger). Der Dateiname
sagt, was drin ist, etwa `onepiece-sammlung-cardmarket-2026-12-19.csv` oder
`onepiece-tausch-tabelle-2026-12-19.csv` für den Ordner „Tausch".

> **Cardmarket nimmt von privaten Konten keine Datei an.** Hochladen geht über **TCGPowerTools**,
> einen Partnerdienst von Cardmarket (dort das Cardmarket-Konto verbinden, dann die Datei
> hochladen). Für eine Wunschliste brauchst du nichts davon — der Text passt direkt in
> Cardmarkets „Wants".

Die Spalten der Excel-Tabelle: Kartennummer, Name, Set, Seltenheit, Kartentyp, Farbe, Anzahl,
Einzel- und Gesamtpreis, Ordner, Sprache, Zustand, „Zum Tauschen", „Auch in" (weitere Ordner derselben Karte),
Erkennungsart, Scandatum und Preisstand. Ganz rechts stehen drei technische
Spalten (Alt-Art, Ordner-ID, gewählte Cardmarket-Version) — die braucht die App beim
Wiedereinlesen, im Alltag kannst du sie ignorieren.

> ⚠️ **Für eine Sicherung „Speichern" wählen** — oder beim Teilen wirklich irgendwohin schicken
> (Drive, Mail an dich selbst). Nur das Teilen-Fenster zu öffnen genügt nicht.

### Karte von Hand hinzufügen (ab Version 0.14.0)

Für Karten, die sich nicht scannen lassen, oder wenn du lieber tippst. Drei Wege zur Suche:

| Wo | Knopf |
| --- | --- |
| Sammlung | **⊕** oben rechts |
| Scannen | **Lupe** oben rechts neben dem Ordner |
| Liste einlesen | „Einzelne Karte per Name suchen" |

Gesucht wird nach **Name, Nummer, Set, Seltenheit oder Produkt** — Groß- und Kleinschreibung und
Punkte sind egal: „edward newgate" findet „Edward.Newgate", „op17040" die OP17-040. Mehrere Wörter
grenzen ein: **„newgate sp"** findet nur die SP-Karte, „zoro op01" die Zoros aus OP01, „newgate
parallele" nur die Parallelen.

Jedes Motiv steht mit **Bild** da — tippe auf das, das deine Karte zeigt (aufs Bild selbst tippen
vergrößert es). Dann Anzahl und Ordner wählen und **hinzufügen**. Große Mengen tippst du direkt in das Feld
(ab Version 0.24.0). Die Suche bleibt offen, du kannst
gleich die nächste Karte eintragen. Steht die Karte auf deiner Wunschliste, wird sie wie beim
Scannen abgehakt; „Rückgängig" in der Meldung nimmt beides zurück.

### Liste einlesen

Das Symbol daneben (Pfeil nach unten) liest Karten **in** die Sammlung. Es ist immer da, auch
wenn die Sammlung leer ist — genau dann braucht man es nämlich.

Vier Arten von Listen werden erkannt, ohne dass du etwas einstellen musst:

| Was | Beispiel |
| --- | --- |
| **Sicherungsdatei** | die `.json` aus deiner eigenen Sicherung — stellt alles wieder her, samt Ordnern und Preisauswahl |
| **Eigene CSV** | die `.csv` aus deiner Sicherung |
| **Deckliste** | `4xOP01-001 2xST01-002 …` — das Format, das Deck-Seiten und Simulatoren ausgeben |
| **Nummernliste** | eine Nummer je Zeile. `OP01-001`, `OP01-001 x3`, `3 OP01-001` und `4x OP01-001` gehen alle |
| **Cardmarket-Datei** | die Bestandsdatei aus deinem Cardmarket-Konto, oder die Cardmarket-Datei aus dem Export dieser App |

Zwei Wege hinein: **Datei auswählen** oder **Text einfügen** (für Decklisten aus der Zwischenablage).

**Vor dem Übernehmen kommt immer eine Vorschau** mit:

- wie viele Karten erkannt wurden und was sie wert sind
- welche Nummern über eine Korrektur gefunden wurden (`OP1-1` → `OP01-001`)
- welche Zeilen **nicht** zugeordnet werden konnten — aufklappbar, nichts verschwindet stillschweigend
- wohin die Karten sollen: aktueller Ordner, neuer Ordner, oder die Ordner aus der Datei
- wie gerechnet wird:

| | Was passiert |
| --- | --- |
| **Dazuzählen** | Alles kommt obendrauf. Der Normalfall. |
| **Auf Anzahl auffüllen** | Ergänzt nur, was noch fehlt — für Listen, die du schon halb gescannt hast |
| **Ersetzen** | Zielordner leeren und neu befüllen. Bei einer Sicherungsdatei die vollständige Wiederherstellung |

**Wie viele Karten gehen?** Seit Version 0.24.0 beliebig viele. Vorher brach die App nach 5.000 Karten ab und
kürzte jede Zeile auf 99. Steht in einer Zeile eine auffallend hohe Zahl, nennt die Vorschau sie zum
Nachprüfen. Mehr als 10.000 Stück in einer einzelnen Zeile hält die App für einen Tippfehler.

Falls doch etwas schiefgeht: Direkt nach dem Import steht **Rückgängig** in der Meldung, und
solange kein zweiter Import hinterherkommt, auch dauerhaft unten im Import-Fenster.

**Sprache und Zustand** übernimmt die App seit Version 0.20.0, aus der Cardmarket-Datei ebenso wie aus den
Dateien anderer Sammel-Apps. Kennt sie einen Wert nicht, sagt sie es in der Vorschau.

**Was aus Cardmarket nicht mitkommt:** deine eigenen Verkaufspreise — dafür hat die App kein Feld. Die Karten selbst werden über die Produktnummer
zugeordnet und treffen damit genau die richtige Druckvariante. Ist das nicht die Version, die die
App von sich aus nehmen würde, merkt sie sich deine Version — die Meldung nach dem Einlesen sagt,
bei wie vielen Karten.

### Japanische Karten

Japanische Karten funktionieren ohne Zusatzschritt — die Kartennummer ist auch dort in
lateinischer Schrift aufgedruckt und wird normal erkannt. Dass sie japanisch sind, sieht die App
nicht: Stelle beim Scannen unter **Neue Karten** „Japanisch" ein.

Zusätzlich sind **115 Karten im Katalog, die nie auf Englisch erschienen sind** (vor allem Promos
und Starter-Deck-Karten). Die sind in den Kartendetails mit „nur auf Japanisch erschienen"
gekennzeichnet.

Was die App **nicht** unterscheiden kann: ob du den englischen oder den japanischen Druck
derselben Karte in der Hand hältst. Beide tragen dieselbe Nummer, und am Bild sind sie zu
ähnlich. Angezeigt wird dann das englische Artwork.

> **Die Sammlung bleibt erhalten.** Sie wird auf dem Gerät gespeichert und ist beim nächsten
> Öffnen wieder da.

### Karten — alle Karten durchsuchen (ab Version 0.15.0)

Der dritte Reiter unten. Er zeigt **alle Karten des Spiels**, nicht nur deine — wie die Suche bei
Cardmarket.

**Suchen:** Name, Nummer, Set oder Produkt eintippen. **„op18"** zeigt alle Karten aus OP-18,
auch die SP-Karten aus dem OP-18-Display, die eine fremde Nummer tragen. „zoro" zeigt alle Zoros,
mehrere Wörter grenzen ein („zoro op01").

**Sortieren** (erster Knopf unter der Suche):

| Sortierung | |
| --- | --- |
| Nummer | wie im Sammelalbum: Set für Set (OP, EB, ST, PRB, Promos), darin nach Kartennummer, die Normalversion vor ihren Parallelen |
| Preis aufsteigend / absteigend | Karten ohne Preis stehen immer am Ende |
| Name A–Z / Z–A | bei gleichem Namen nach Nummer |
| Seltenheit | seltenste zuerst: TR, SP, SEC, SR, Leader, R, UC, C, Promos am Ende. Bei gleicher Seltenheit die Parallelen zuerst, dann die teurere |

**Set wählen** (zweiter Knopf): eine Liste aller Sets mit Kartenzahl. Das ✕ am Knopf hebt die Wahl
wieder auf.

**Filter** (dritter Knopf): Seltenheit, Farbe, Kartentyp, nur Normalversionen oder nur
Parallelen & SP, **Habe ich / Fehlt mir** und eine **Preisspanne von … bis … Euro**. Der Knopf
zeigt, wie viele Filter aktiv sind; „Filter löschen" setzt alles zurück, Suche und Set bleiben.

Rechts in jeder Zeile steht der Preis und, wenn du die Karte hast, **×2** für deine Anzahl. Eine
Karte antippen zeigt die Details: Bild, Preis mit Verlauf, alle Motive dieser Nummer, alle
Cardmarket-Versionen und den Effekttext. **Zur Sammlung** nimmt sie mit Anzahl und Ordner auf,
**Angebote aus Deutschland** öffnet ihre Cardmarket-Seite (ab Version 0.16.0).

### Übersicht (ab Version 0.10.0)

Der vierte Reiter unten, zwischen Karten und Decks. Er braucht beim ersten Öffnen kurz Internet,
danach geht er auch offline mit dem zuletzt geladenen Stand.

**Wert deiner Sammlung** — oben die große Zahl ist der heutige Wert, darunter die Veränderung
seit 7 und seit 30 Tagen (▲ grün = gestiegen, ▼ rot = gefallen). Die Kurve zeigt, was deine
**heutigen** Karten an jedem Tag wert waren — sie beginnt am 4. Oktober 2026, seitdem werden die
Preise gesammelt. **Antippen oder darüberwischen** zeigt Datum und Wert des jeweiligen Tages.
„Werte als Liste" darunter zeigt dieselben Zahlen zum Nachlesen. Nach unten ziehen lädt neu.

**Sets** — je Set, wie viele Grundkarten du hast, etwa *OP01 · Romance Dawn — 87 von 175*. Rechts steht,
was die fehlenden Karten zum heutigen Preis kosten würden. Antippen zeigt die fehlenden Karten,
günstigste zuerst. Ein komplettes Set bekommt einen grünen Haken und das Wort *komplett*.

**Master-Set (ab Version 0.22.0)** — der dünne Balken darunter zählt alles, was es zu dem Set gibt:

| | Was zählt |
| --- | --- |
| **Normales Set** (dicker Balken) | jede Grundkarte einmal. Ob normal oder Foil, ist egal |
| **Master-Set** (dünner Balken) | dazu alle Alt-Arts und Sondermotive, und bei Magic, Pokémon, Lorcana und Final Fantasy jede Karte **normal und als Foil** (Reverse Holo) |

Auf der Seite des Sets schaltest du oben zwischen beiden um. Beim Master-Set zeigen die Knöpfe, was fehlt,
etwa **Foil · 12**: Ein Tipp darauf, dann **„Alle 12 fehlenden auf die Wunschliste"**, und genau diese
Karten sind vorgemerkt.

Viele Commander-Decks und Promos von Magic haben kein Grundset. Dort zählen alle Motive zum normalen Set.

Sets, aus denen du noch keine Karte hast, stehen eingeklappt unter **Weitere Sets**.

**Preiskurve je Karte** — in den Kartendetails (Karte in der Sammlung antippen) steht unter dem
Preis jetzt sein Verlauf, mit dem tiefsten und höchsten Stand.

> **Gut zu wissen:** Kurven und Set-Kosten rechnen mit der Druckvariante, die die App automatisch
> zugeordnet hat. Hast du bei einer Karte eine andere Version gewählt, steht ein Hinweis dabei.
> Nur auf Japanisch erschienene Karten zählen nicht zur Set-Gesamtzahl.

### Wunschliste (ab Version 0.11.0)

Karten, die du noch suchst — mit den Kosten zum heutigen Preis. Sie steht in der **Übersicht**
direkt unter dem Sammlungswert. Antippen öffnet die ganze Liste.

**So kommen Karten drauf:**

| Wo | Was passiert |
| --- | --- |
| Übersicht → ein Set antippen | ☆ neben jeder fehlenden Karte, oder **„Alle fehlenden auf die Wunschliste"** |
| Decks → Meta → eine Deckliste antippen | **„Fehlende Karten auf die Wunschliste"** — mit der Anzahl, die dir noch fehlt (das Deck braucht 4, du hast 1 → 3 gesucht) |
| Sammlung → eine Karte antippen | ☆ neben dem Namen, etwa um weitere Exemplare zu suchen |

Steht eine Karte schon drauf, zählt die **größere** Anzahl, nicht die Summe: Brauchst du sie
einmal fürs Set und dreimal fürs Deck, suchst du drei.

**In der Liste:** mit − und + die Anzahl ändern, das Teilen-Symbol oben schickt die Liste im
Deckformat (`4xOP01-001 …`) — passt in jeden Chat mit einem Händler. Der Papierkorb leert sie
nach Rückfrage.

**Beim Scannen wird automatisch abgehakt:** Hältst du eine gesuchte Karte vor die Kamera, zählt
die Wunschliste herunter und meldet es kurz. Eine **Alt-Art erfüllt dabei auch den Wunsch nach
der Normalversion** (zum Spielen ist das Artwork egal) — umgekehrt nicht: Wer die Alt-Art sucht,
will die Alt-Art. Mit Foil ist es genauso.

Wartest du auf einen guten Preis? Tippe unter der Karte auf **Zielpreis setzen**, dann meldet sich die App
(siehe [Zielpreis](#zielpreis-je-karte-ab-version-0210)).

Die Wunschliste steckt in der **Sicherung** mit drin und kommt beim Wiederherstellen zurück.

### Eigene Decks (ab Version 0.12.0)

Im Reiter **Decks** oben auf **Meine Decks** umschalten. Drei Wege zu einem Deck:

| Weg | So geht's |
| --- | --- |
| **Neues Deck** | Leader aussuchen (Suche nach Name, Nummer oder Farbe), dann „Karten hinzufügen" |
| **Liste einfügen** | eine Deckliste aus der Zwischenablage, etwa von einer Deck-Seite (`1xOP01-001 4xOP01-013 …`). Der Leader wird darin erkannt |
| **Turnierdeck als Vorlage** | **Meta** → einen Leader und darin eine Deckliste antippen → **„Als eigenes Deck übernehmen"**, danach nach Belieben umbauen |

**Im Deck siehst du, von oben nach unten:**

- den **Leader**, mit „Ändern" austauschbar
- die **Prüfung**: „38 / 50 Karten" mit Balken. Stimmt alles, steht dort ein grüner Haken und
  *spielbereit*. Sonst steht darunter in Worten, was fehlt oder nicht passt
- das **Spielprotokoll** mit deiner eigenen Siegquote, siehe [unten](#spielprotokoll-ab-version-0220)
- die **Kostenkurve**: wie viele Karten je Kosten 0 bis 10+, dazu Charaktere, Events, Stages und
  die Counter-Werte
- den **Abgleich mit der Sammlung**: „41 von 50 Karten in deiner Sammlung" — jedes Artwork zählt.
  Ein Knopf setzt die fehlenden auf die **Wunschliste**
- die **Karten**, nach Typ und Kosten geordnet, Anzahl mit − und +. Passt eine Karte nicht, steht
  es rot darunter, etwa „Farbe passt nicht zum Leader"

Oben rechts schickt das **Teilen-Symbol** die Liste im Deckformat, eine Zeile je Karte
(`4xOP01-013`), der Leader als `1x` zuerst — das verstehen Simulatoren und Deck-Seiten, und die
App liest es selbst wieder ein. Unter ⋮ stehen
**Umbenennen** (geht auch durch Antippen des Namens), **Deck duplizieren** und **Löschen**. Löschen entfernt die
Liste und ihr Spielprotokoll, nicht die Karten deiner Sammlung.

**Karten in ein anderes Deck kopieren oder verschieben (ab Version 0.24.0):** im Deck eine Karte gedrückt
halten (oder **Auswählen**), weitere antippen, dann unten **Kopieren** oder **Verschieben** und das Deck
antippen. **In ein neues Deck** legt gleich eins an, mit demselben Leader oder Commander und demselben Format.
Was im anderen Deck nicht erlaubt ist, steht dabei, gesperrt wird nichts. Mit **Rückgängig** in der Meldung
nimmst du es zurück. Deine Sammlung ändert sich dadurch nicht.

**Deck duplizieren** legt eine Kopie an, zum Ausprobieren einer zweiten Fassung. Das Spielprotokoll bleibt beim
Original.

**„Karten hinzufügen"** zeigt nur, was zum Leader passt: seine Farben, und bei Leadern mit eigener
Regel nur erlaubte Karten. Bei Karten, die du besitzt, steht „×2 im Besitz" dabei. Ist eine Nummer
schon viermal im Deck, ist das + ausgegraut.

**Was geprüft wird** — nach den offiziellen Regeln (Comprehensive Rules 1.2.1):

| Regel | Im Detail |
| --- | --- |
| 1 Leader, genau 50 Karten | der Leader zählt nicht zu den 50 |
| höchstens 4 je Kartennummer | Alt-Arts haben dieselbe Nummer und zählen mit: 2× normal + 2× Alt-Art = 4 |
| nur Farben des Leaders | zweifarbige Leader erlauben beide Farben. Eine zweifarbige Karte braucht **beide** Farben im Leader |
| Karten ohne Kopiengrenze | z. B. Pacifista (OP01-075) — auf der Karte steht, dass beliebig viele erlaubt sind |
| Regeln einzelner Leader | Rayleigh (OP12-001): keine Karten ab Kosten 5 · Imu (OP13-079): keine Events ab Kosten 2 · Nami (P-117): nur {East Blue}-Karten |

> **Nicht geprüft: Sperrlisten** (verbotene oder begrenzte Karten). Die stehen nicht in den Daten
> der App. Vor einem Turnier die aktuelle Liste auf der offiziellen Seite ansehen.

Kommt ein neuer Leader mit einer Deckbau-Regel heraus, die die App noch nicht kennt, steht dort
*spielbereit\** mit Stern — samt dem Wortlaut der Regel zum Selbstprüfen. Die App sagt also nie
stillschweigend „spielbereit", wenn sie etwas nicht prüfen konnte.

**Wie verlässlich ist die Prüfung?** Getestet an **4.918 echten Turnierdecks**: 97 % gelten als
spielbereit. Bei den übrigen liegt der Fehler nachweislich in der abgeschriebenen Liste der Quelle
— 49 statt 50 Karten, dieselbe Karte zweimal gelistet, fehlende Leader-Zeile, Zahlendreher in
einer Nummer.

Deine Decks stecken in der **Sicherung** mit drin und kommen beim Wiederherstellen zurück.

### Spielprotokoll (ab Version 0.22.0)

Wie gut läuft dein Deck wirklich, und gegen wen verlierst du? Trag nach der Partie ein, wie sie ausging. Das
geht in allen Spielen.

**Eintragen:** eigenes Deck öffnen → **Partie eintragen** → **Gewonnen**, **Verloren** oder
**Unentschieden** → **Speichern**. Freiwillig dazu:

- das **Deck des Gegners**: tippen oder einen Vorschlag nehmen. Zuerst kommen Gegner, die du schon hattest,
  dann Leader, Commander oder die Decks aus der Rangliste. Freier Text geht auch
- eine **Notiz**, etwa „zu wenig Karten gezogen"

In Commander-Decks gibt es **Weiterer Gegner** für Runden zu dritt oder viert.

**Ansehen:** Im Deck steht deine Siegquote. **Alle ansehen** zeigt sie **je Gegner** und darunter jede Partie.
Eine Partie antippen, um sie zu ändern oder zu löschen. In der Liste deiner Decks steht kurz
*8 Partien · 63 % gewonnen*.

> **So wird gerechnet:** gewonnene durch gewonnene und verlorene Partien. Unentschieden zählen nicht mit, genau
> wie in den Ranglisten. Bei wenigen Partien sagt die Zahl noch nicht viel, deshalb stehen Siege und Niederlagen
> immer dabei. In einer Commander-Runde zu viert ist 25 % der Durchschnitt, nicht 50 %.

Das Protokoll gehört zum Deck: Es steckt in der **Sicherung**, und wer das Deck löscht, löscht es mit.

---

## 4. Die anderen Spiele (ab Version 0.18.0)

### Was beim Scannen scharf sein muss

| Spiel | Worauf es ankommt |
| --- | --- |
| **Magic** | der **Name oben** und die **kleine Zeile unten links** (etwa `R 0266 · NEO • EN`). Der Name sagt, welche Karte es ist, die Zeile, welche Ausgabe |
| **Pokémon** | die **Nummer unten** (`080/198`), dazu der Name oben |
| **Lorcana** | die Zeile **unten links** (`102/204 • EN • 7`) |
| **Dragon Ball** | die Kartennummer **unten rechts** (`FB01-001`) |
| **Final Fantasy** | die Kartennummer **unten** (`1-182L`, bei Nachdrucken `Re-137C/16-099C`), dazu der Name |

Die Stellen sind im Rahmen markiert. Deutsche Karten erkennt die App auch.

**Falsche Ausgabe?** Dieselbe Magic-Karte gibt es oft in Dutzenden Ausgaben. Ist die kleine Zeile nicht
lesbar, nimmt die App eine wahrscheinliche und sagt das dazu. Unten in der Leiste **zuletzt gescannt**
auf **Andere Ausgabe wählen** tippen und die richtige antippen — oder später in den Kartendetails.

**Foil und Reverse Holo** kann die Kamera nicht erkennen. Bevor du solche Karten scannst, oben den
Schalter **Foil** (bei Pokémon **Reverse Holo**) einschalten — und danach wieder aus. Beide Fassungen
haben ihren eigenen Preis.

**Final Fantasy, Full Art:** Diese Karten tragen dieselbe Nummer wie die normalen. Die App trägt deshalb die
normale ein. Umstellen: in der Leiste **zuletzt gescannt** oder in den Kartendetails auf **Andere Ausgabe
wählen** tippen und die Full Art nehmen.

### Ranglisten

Im Reiter **Decks** unter **Meta**. Oben steht die Quelle, darunter wählst du das Format:

| Spiel | Formate | Was der Rang bedeutet |
| --- | --- | --- |
| **Magic: Commander** | private Runden, 1,3 Mio. Partien | **Siegquote** jedes Commanders. Der Durchschnitt liegt bei rund 33 %, nicht bei 50 %, weil drei oder vier Spieler am Tisch sitzen |
| **Magic: cEDH, Standard, Pioneer, Modern, Legacy, Vintage, Pauper, Premodern, Duel Commander** | Turniere | **Anteil** an den vorn platzierten Decks. Eine Siegquote gibt es dort nicht. Zeitraum wählbar: 2 Monate, 2 Wochen, große Turniere |
| **Pokémon: Standard, Expanded** | Online-Turniere | **Siegquote**, mit der Bilanz gegen die häufigsten Gegner |
| **Lorcana** | Online-Turniere bis **November 2025** | Siegquote. Neuere freie Daten gibt es nicht; aktuelle Tierlists öffnen sich über **Quelle** im Browser |
| **Dragon Ball** | – | Keine Seite gibt ihre Rangliste an Apps weiter. Fünf Seiten stehen als Links bereit |
| **Final Fantasy** | – | Ebenso. Links führen zu FFDecks, Materia Hunter und zur offiziellen Seite |

Sortieren und Filtern geht wie bei One Piece: Voreingestellt stehen die besten oben, auf Wunsch zuerst,
was du schon hast. Bei Commander blendet **ab 500 Partien** selten gespielte aus — der Knopf ändert die
Grenze. Einen Decktyp antippen zeigt seine Decklisten mit dem Abgleich zu deiner Sammlung.

### Precons (Magic)

Unter **Decks → Precons** stehen 752 fertige Decks, zuerst die **Commander-Decks**. Über den zweiten Knopf
kommst du zu den anderen Arten. Zu jedem Deck siehst du:

- den **Commander**, das Set und das Erscheinungsjahr
- was die Karten heute **einzeln wert** sind
- **wie viele davon du schon hast**
- wie gut sein **Commander** abschneidet. Das gilt für alle Decks mit ihm, nicht für das Precon selbst;
  eine freie Precon-Rangliste gibt es nicht (die von Playgroup.gg ist verlinkt)

Antippen zeigt die ganze Liste. **Als eigenes Deck übernehmen** legt eine Kopie zum Umbauen an.

### Eigene Decks

Wie bei One Piece, mit den Regeln des Spiels. Das Format stellst du im Deck oben rechts um.

| Spiel | Die App prüft |
| --- | --- |
| **Magic** | Commander: 100 Karten, jede einmal, Farbidentität, Bannliste. Andere Formate: ab 60 Karten, höchstens 4 gleiche, Bannliste. Das Sideboard verwaltet die App nicht |
| **Pokémon** | genau 60 Karten, höchstens 4 gleichen Namens, mindestens ein Basis-Pokémon, im Format erlaubt |
| **Lorcana** | ab 60 Karten, höchstens 4 gleiche, höchstens zwei Tinten |
| **Dragon Ball** | 1 Leader und 50 Karten, höchstens 4 je Nummer, Farben des Leaders. Keine Sperrliste |
| **Final Fantasy** | genau 50 Karten, höchstens 3 je Nummer, dazu bis zu 8 Limit-Break-Karten. Die Sperrliste prüft die App nicht, sie ist unter **Quelle** verlinkt |

**Jede Ausgabe zählt:** Braucht ein Deck einen Sol Ring, genügt der aus jedem Set.

Das [Spielprotokoll](#spielprotokoll-ab-version-0220) gibt es hier genauso.

### Listen einlesen

Neben Nummern gehen auch Namen: `4 Lightning Bolt`, `1 Sol Ring (CMM) 396`, `4 Charizard ex OBF 125`,
`4 Elsa - Snow Queen`. Fehlt die Ausgabe, nimmt die App die neueste und sagt es in der Vorschau. Eine
Sicherung lässt sich nur in das Spiel einlesen, aus dem sie stammt.

---

## 5. Zu den Preisen

Die Preise sind **echte Cardmarket-Preise**. Angezeigt wird Cardmarkets **Trendpreis**, der Stand
steht unter dem Betrag. Fehlt der Trend, nimmt die App einen Durchschnittspreis — genauso macht es
Scryfall bei Magic.

Sie stammen aus den Export-Dateien, die Cardmarket seit Juli 2025 selbst täglich veröffentlicht und
ausdrücklich zur Nutzung in eigenen Anwendungen freigibt — kein API-Zugang, kein Scraping.

### Welche Version hast du? (ab Version 0.13.0)

Cardmarket führt **pro Kartennummer oft mehrere Versionen**: den Booster-Druck, Parallelen,
Nachdrucke in späteren Produkten (etwa „The Best"), Promos — und dazu asiatische und japanische
Auflagen. Die Preise liegen weit auseinander: Edward.Newgate **OP17-040** gibt es viermal, zwischen
0,06 € und 74 €.

In den **Kartendetails** (Karte in der Sammlung antippen) stehen deshalb zwei Abschnitte:

| Abschnitt | Was du dort machst |
| --- | --- |
| **Motiv** | Alle Bilder dieser Nummer — Normalversion, Parallelen, Nachdrucke, jeweils mit dem Produkt, aus dem sie stammen. Tippe auf das Bild, das deine Karte zeigt (lange drücken vergrößert). Hast du mehrere Exemplare, fragt die App, ob alle oder nur eins umgestellt werden |
| **Welche Version hast du?** | Alle Cardmarket-Versionen, nach Ausgabe sortiert, mit Preis. Tippe auf deine. Gehört sie zu einem anderen Motiv — etwa die 25-€-Version zur Parallele —, stellt die App das Motiv gleich mit um |

Die App schlägt selbst eine Version vor und sagt, wie sicher das ist:

| Angabe | Bedeutung |
| --- | --- |
| ✅ **automatisch, eindeutig zugeordnet** | In der Ausgabe dieses Motivs gibt es genau eine Version |
| ⚠️ **automatisch, Normal und Parallele unterschieden** | Zwei Versionen; die teurere gilt als Parallele |
| ❓ **automatisch, Zuordnung unsicher** | Mehrere Versionen in derselben Ausgabe — bitte kurz prüfen |
| ❓ **keine Version zugeordnet** | Zu diesem Motiv (meist ein Turnier- oder Sammelmotiv) fand sich bei Cardmarket nichts Passendes — bitte selbst wählen |
| ✓ **von dir gewählt** | Deine Wahl. „zurücksetzen" geht zurück zum Vorschlag |

Deine Wahl gilt für alle Exemplare dieser Karte und bleibt gespeichert. In der Sammlung zeigt ein
kleines **❓** neben dem Betrag, dass der Vorschlag unsicher war.

> **„Asia Region Legal"** sind englische Karten für den asiatischen Markt, **„Non-English"** meist
> japanische. Beide sind bei Cardmarket oft viel günstiger. Von sich aus nimmt die App immer die
> normale englische Ausgabe.

> ⚠️ **Mit Version 0.13.0 ändern sich viele Preise — zu Recht.** Bis dahin hat die App für die Sets
> **OP05 bis OP16 und EB01 bis EB03** versehentlich die Preise der japanischen bzw. asiatischen
> Auflage gezeigt: Cardmarket legt diese Ausgaben Monate vor der englischen an, und die App hielt
> die zuerst angelegte für das Original. Deshalb macht der Wertverlauf in der Übersicht am
> 24.11.2026 einen Sprung. Frühere Tage lassen sich nicht nachträglich korrigieren — die
> englischen Preise von damals sind nicht gespeichert.

### Bleiben die Preise aktuell?

Ja. Die App holt sich beim Start die **tagesaktuellen Preise** — eine neue App-Version ist dafür
nicht nötig. Der Stand steht unter jedem Betrag. Die Liste aller Versionen kommt ebenfalls täglich
neu; taucht bei Cardmarket eine neue Version auf (ein Nachdruck in einem neuen Set), erscheint sie
in der Auswahl.

Ohne Internet gelten die zuletzt geladenen Preise, und davor die in der App mitgelieferten. Es
steht also immer ein Preis da, höchstens ein älterer.

Deine Auswahl bleibt dabei richtig: Gespeichert wird **welche Version** du gewählt hast (ihre
Cardmarket-Nummer), nicht der Betrag und nicht ihr Platz in der Liste.

### Angebote aus Deutschland ansehen (ab Version 0.16.0)

Der Trendpreis ist ein Durchschnitt über ganz Europa. Was eine Karte gerade bei Verkäufern **aus
Deutschland** kostet, zeigt Cardmarket selbst — und dorthin führt der Knopf **Angebote aus
Deutschland** in den Kartendetails: in der Sammlung, im Reiter „Karten" und in den
Preisänderungen.

Er öffnet die Cardmarket-Seite **genau deiner Version** — der, nach der sich der Preis in der App
richtet, also deiner Wahl, falls du eine getroffen hast — mit dem Filter **Verkäufer aus
Deutschland**. Ab Version 0.16.1 ist das die Produktseite selbst, zum Beispiel
`…/Singles/The-Dominance-of-God/Loki-OP17-119-V2?sellerCountry=7`, ohne Anmeldung. Die Seite
erscheint als Browser-Tab über der App; **Zurück** oder das **✕** oben links bringt dich zurück.
Dort stehen alle Angebote mit Preis, Zustand und Sprache. Du kannst anders sortieren, weitere
Filter setzen oder den Länderfilter wieder entfernen.

| Wo | Was sich öffnet |
| --- | --- |
| Knopf **Angebote aus Deutschland** | die Version, die für die Karte gilt. Darunter steht, welche (z. B. „The World's Strongest Warriors") |
| Knopf **Alle Versionen auf Cardmarket** | erscheint, wenn die Seite deiner Version noch nicht sicher bekannt ist — etwa bei manchen Promos und Starter-Decks oder wenn Cardmarket zwei gleichnamige Versionen anders zählt als üblich. Es öffnet sich die Übersicht aller Versionen der Karte; tippe dort die Version an, die unter dem Knopf genannt ist |
| **Pfeil-Symbol** neben einer Version | genau diese Version — ist ihre Seite nicht sicher bekannt, die Übersicht aller Versionen. Deine Wahl ändert sich dadurch nicht |
| Knopf **Auf Cardmarket suchen** | erscheint, wenn zu einem Motiv keine Cardmarket-Version bekannt ist: die Suche nach der Kartennummer |

Die App rät keine Adresse: Lieber zeigt sie dir alle Versionen, als dich auf eine falsche Seite zu
schicken, deren Preise richtig aussähen. Welche Seiten sicher bekannt sind, lernt sie täglich
dazu, ohne dass du etwas aktualisieren musst.

> **Gut zu wissen:** Die Kennzahlen **oben** auf der Cardmarket-Seite (Preis-Trend,
> Durchschnittspreise) gelten für ganz Europa — gefiltert ist nur die **Liste der Angebote**
> darunter. Kaufen kannst du direkt dort, wenn du im Browser bei Cardmarket angemeldet bist. Beim
> ersten Besuch fragt Cardmarket nach Cookies.

Eine eigene Angebotsliste in der App gibt es nicht: Einzelne Angebote gibt Cardmarket nur auf
seiner Website heraus. Die App bringt dich deshalb direkt zur richtigen Seite.

### Welche Karten teurer oder günstiger wurden (ab Version 0.15.0)

In der Sammlung unter dem Kopf auf **Preisänderungen** tippen. Oben wählst du den Zeitraum —
**1 Tag**, **7 Tage** oder **30 Tage** — und siehst:

- **Vergleich 12.12. → 19.12.**, wie viele Karten teurer und günstiger wurden, und was das für
  deine ganze Sammlung ausmacht
- je Karte: Preis vorher → heute, die Änderung in Euro und Prozent, und bei mehreren Exemplaren
  die Änderung für alle zusammen. Ein **⚡** markiert auffällige Änderungen — mindestens so groß
  wie die Schwelle des Preisalarms

| Knopf | Was er tut |
| --- | --- |
| **Alle / Gestiegen / Gefallen** | Richtung. Bei „Alle" stehen starke Verluste genauso oben wie starke Gewinne |
| **⚡ ab 1,00 €** | nur auffällige Änderungen (der Betrag ist die Schwelle des Preisalarms) |
| **Spanne** | eigene Grenzen: **Änderung je Karte** von … bis … Euro und **heutiger Preis** von … bis … Euro. Leer heißt offen, ein Minus steht für gefallene Karten. Drei Vorschläge zum Antippen: *Bulk wird wertvoll* (heute ab 1 €, um mindestens 0,50 € gestiegen), *über 5 € teurer*, *über 1 € günstiger* |
| **Sortierung** | größte Änderung in Euro, in Prozent, für alle Exemplare zusammen, heutiger Preis oder Name |

Nach unten ziehen lädt neu. Eine Karte antippen öffnet ihre Details mit Preiskurve.

> **Gut zu wissen:** Verglichen wird mit dem Preisverlauf, den die App täglich sammelt — der gilt
> für die automatisch zugeordnete Version. Karten, bei denen du eine andere Version gewählt hast,
> fehlen deshalb in dieser Liste (unten steht, wie viele); der Preisalarm prüft sie trotzdem, mit
> dem Preis deiner Version. Verglichen wird höchstens ab dem 24.11.2026 — davor waren viele Preise
> falsch (siehe oben).

### Preisalarm (ab Version 0.15.0)

Eine Mitteilung aufs Handy, wenn eine Karte deiner Sammlung deutlich teurer wird. Einschalten:
**Preisänderungen** → oben **Preisalarm aus** antippen.

1. **Mitteilung bei starker Preisänderung** einschalten. Beim ersten Mal fragt Android, ob die App
   Mitteilungen senden darf → **Zulassen**.
2. **Ab welcher Änderung je Karte?** — Betrag eintippen oder einen Vorschlag antippen (0,50 € bis
   10 €). Mindestens 0,05 €.
3. Wer auch fallende Preise gemeldet haben will: **Auch melden, wenn Karten günstiger werden**.
4. **Speichern**.

**Probemitteilung senden** zeigt sofort, wie eine Meldung aussieht.

Ab dann prüft die App **alle 6 Stunden im Hintergrund**, auch wenn sie geschlossen ist. Eine
Meldung sieht so aus: *„Nami ist teurer geworden: +1,20 €"*, darunter *„OP01-016: 0,20 € → 1,40 €
seit 15.12."*. Bei mehreren Karten kommt eine Mitteilung mit einer Zeile je Karte. Antippen öffnet
die Preisänderungen; oben unter **Zuletzt gemeldet** steht, was zuletzt gemeldet wurde, und in der
Sammlung zeigt der Knopf „Preisänderungen · 2 neu".

**Womit wird verglichen?** Die App merkt sich je Karte einen Vergleichspreis: beim Einschalten den
heutigen, nach jeder Meldung den gemeldeten. Ein Anstieg über mehrere Tage zählt also mit —
0,20 → 0,60 → 1,10 → 1,40 € meldet sich bei 1 € Schwelle am dritten Tag, auch wenn kein einzelner
Tag 1 € ausmacht. Fällt eine Karte und werden Rückgänge nicht gemeldet, rutscht der Vergleichspreis
mit nach unten: Erholt sie sich danach um den Betrag, kommt eine Meldung.

> **Grenzen:** Cardmarket-Preise kommen einmal am Tag — öfter als täglich kann sich nichts ändern.
> Im **Energiesparmodus** kann Android die Prüfung um Stunden verschieben. Und es ist eine Prüfung
> auf dem Handy, keine Nachricht von einem Server: Ist das Handy lange aus, kommt die Meldung beim
> nächsten Lauf.

### Zielpreis je Karte (ab Version 0.21.0)

Der Preisalarm oben gilt für die ganze Sammlung. Ein Zielpreis gilt für genau eine Karte, auch wenn du sie
noch nicht hast, und auch bei ausgeschaltetem Preisalarm.

1. Karte antippen, im Reiter **Karten** oder in der Sammlung.
2. **Zielpreis setzen**. Auf der Wunschliste steht der Knopf direkt unter jeder Karte.
3. Betrag eintragen: **höchstens so viel kostet** (zum Kaufen), **mindestens so viel kostet** (zum
   Verkaufen) oder beides. Die Knöpfe −10 %, +25 % und so weiter rechnen vom heutigen Preis aus.
4. **Speichern**. Beim ersten Mal fragt Android, ob die App Mitteilungen senden darf → **Zulassen**.

Die Mitteilung sieht so aus: *„Zielpreis erreicht: Roronoa Zoro 2,72 €"*, darunter *„OP01-001: 3,50 € →
2,72 € · dein Ziel: höchstens 3,00 €"*.

Alle Zielpreise stehen unter **Preisänderungen**, die erreichten zuerst. Dort oder im Kartenblatt änderst
oder entfernst du sie.

> **Gemeldet wird der Moment, in dem die Grenze überschritten wird**, nicht jeder Tag danach. Ist der Betrag
> beim Setzen schon erreicht, sagt die App das gleich und meldet sich erst, wenn der Preis zurückgeht und
> die Grenze danach wieder erreicht. Geprüft wird der Cardmarket-Trend, nicht das günstigste Angebot.

---

## 6. Wenn etwas nicht klappt

**Eingebaute Diagnose:** Halte im Reiter **Scannen** den **Kopfbereich oben** (dort, wo der Ordner
steht) kurz gedrückt. Dann erscheint eine Anzeige mit: wie viele Kamerabilder ankommen, wie viele davon
ausgewertet wurden, welches Bildformat die Kamera liefert, welchen Text die Erkennung zuletzt
gelesen hat und ob ein Fehler auftrat. Nochmal lange drücken blendet sie wieder aus.

Das ist der schnellste Weg, ein Problem einzugrenzen — mach davon einen Screenshot, wenn etwas
nicht geht.

| Problem | Was tun |
| --- | --- |
| Kamera bleibt schwarz | Berechtigung prüfen: Einstellungen → Apps → TCG Scanner → Berechtigungen → Kamera |
| Es wird gar nichts erkannt | Diagnose einblenden (siehe oben). Steht bei „Bilder von der Kamera" eine Zahl, die steigt, kommt das Bild an. Steht bei „Gelesener Text" nichts, liegt es an Licht/Abstand/Drehung — Screenshot schicken |
| Falsche Variante erkannt | Prüfe das Etikett: steht „über Name" dran, war die Kartennummer nicht lesbar. Karte leicht kippen, damit die Nummer unten besser ins Bild kommt |
| Kartenbilder bleiben leer | Internetverbindung — die Bilder werden von der offiziellen Bandai-Seite nachgeladen |
| Beim Öffnen eines Spiels steht „Das hat nicht geklappt" | Beim ersten Öffnen braucht es Internet. Verbindung prüfen, dann **Erneut versuchen**. Danach geht es auch ohne |
| Magic: richtige Karte, falsche Ausgabe | Die kleine Zeile unten links war nicht lesbar. **Andere Ausgabe wählen** in der Leiste unten oder in den Kartendetails |
| App ruckelt / Akku heiß | Über den runden Knopf pausieren, wenn du gerade nicht scannst |
| Kein Preisalarm kommt | **Probemitteilung senden** (Preisänderungen → Preisalarm). Kommt keine, sind Mitteilungen blockiert — der Knopf **Erlauben** führt in die Einstellungen. Kommt sie, aber nie ein echter Alarm: Hat sich wirklich eine Karte um den Betrag bewegt? Die Liste der Preisänderungen zeigt es |
| „Angebote aus Deutschland" verlangt eine Anmeldung bei Cardmarket | So war es in Version 0.16.0. Die App auf 0.16.1 oder neuer aktualisieren ([Aktualisieren](#aktualisieren--ab-version-090-aus-der-app-heraus)) — dann öffnet der Knopf die Produktseite direkt |
| „Angebote aus Deutschland" zeigt auch andere Länder | Auf der Cardmarket-Seite unter **Filter** das Verkäuferland **Deutschland** wählen — und bitte Bescheid geben: Dann hat Cardmarket seine Adressen geändert |
| Cardmarket zeigt „Seite nicht gefunden" | Bitte Bescheid geben, mit Kartennummer und Version — dann stimmt eine Adresse nicht mehr. Bis dahin hilft **Auf Cardmarket suchen** über die Kartennummer |
| Kein Zielpreis kommt an | **Preisänderungen** öffnen. Steht dort „Mitteilungen sind für die App noch nicht erlaubt", auf **Erlauben** tippen. Erreichte Zielpreise stehen in jedem Fall unter **Zuletzt gemeldet** |
| Kachel „Automatische Sicherung" ist rot | Der Ordner wurde gelöscht, umbenannt, oder die SD-Karte fehlt. Kachel antippen → **Anderer Ordner** |
| Bei der Ordnerwahl lässt sich der Ordner nicht verwenden | Android sperrt die oberste Ebene des Speichers und „Download". Einen Unterordner öffnen oder anlegen |
| Karten versehentlich gelöscht | Sammlung → **Gelöscht** → **Alle zurückholen** (ab Version 0.17.0, für alles, was seitdem entfernt wurde) |
| Ein Leader steht in der Tierlist ohne Bild | Er ist neuer als der Kartenkatalog der App. Bild und Farben kommen mit der nächsten App-Version, der Rang stimmt trotzdem |
| „Kein Browser gefunden" | Auf dem Handy ist kein Browser eingerichtet. **Adresse kopieren** und in einem Browser deiner Wahl einfügen |

---

## 7. Web-Variante

Es gibt dieselbe Funktion zusätzlich als Web-App unter
https://feyzaras.github.io/onepiece-scanner/ (im Browser öffnen, über das Menü
„Zum Startbildschirm hinzufügen" installierbar).

Sie ist bewusst die Zweitlösung: Die Texterkennung im Browser ist deutlich langsamer
(ca. 2–4 Sekunden pro Versuch statt mehrmals pro Sekunde). Nützlich zum schnellen Ausprobieren
auf einem beliebigen Gerät, inklusive iPhone oder Rechner mit Webcam.
