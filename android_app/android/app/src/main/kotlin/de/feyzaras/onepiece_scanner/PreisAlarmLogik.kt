package de.feyzaras.onepiece_scanner

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Die Rechnung des Preisalarms - ohne Android-Klassen, damit sie sich auf dem Rechner
 * testen laesst (PreisAlarmLogikTest).
 *
 * Der Preis einer Karte muss genau so bestimmt werden wie in der App (main.dart, _priceOf):
 * hat der Nutzer eine Cardmarket-Version gewaehlt, gilt deren Preis aus versions.json,
 * sonst der Tagespreis der Karte aus prices.json.
 */
object PreisAlarmLogik {
    /** [anzahl] 0: Die Karte liegt nicht in der Sammlung, sie wird nur wegen ihres Zielpreises beobachtet. */
    data class Karte(
        val id: String, val baseId: String, val name: String, val anzahl: Int, val wahl: Long?, val ziel: Ziel? = null,
    )

    /**
     * Zielpreis einer Karte in Cent (App: lib/zielpreis.dart). Melden, wenn sie hoechstens [unter]
     * oder mindestens [ueber] kostet. [ab] ist der Preis, als der Nutzer das Ziel gesetzt hat.
     */
    data class Ziel(val unter: Int?, val ueber: Int?, val ab: Int?) {
        /** "u": Ziel nach unten erreicht, "o": nach oben, "": dazwischen. */
        fun lage(cent: Int): String = when {
            unter != null && cent <= unter -> "u"
            ueber != null && cent >= ueber -> "o"
            else -> ""
        }

        val kennung: String get() = "${unter ?: 0}/${ueber ?: 0}/${ab ?: 0}"
    }

    data class Einstellungen(val an: Boolean, val schwelleCent: Int, val auchFallend: Boolean)

    /**
     * [vorher] ist der Vergleichspreis der Karte, [seit] der Tag, an dem er galt. [lage] steht nur
     * bei einem erreichten Zielpreis, siehe [Ziel.lage].
     */
    data class Treffer(
        val karte: Karte, val vorher: Int, val jetzt: Int, val seit: String? = null, val lage: String = "",
    ) {
        val differenz: Int get() = jetzt - vorher
        val istZiel: Boolean get() = lage.isNotEmpty()

        /** Der gesetzte Betrag, der erreicht wurde. */
        val grenze: Int get() = (if (lage == "u") karte.ziel?.unter else karte.ziel?.ueber) ?: 0
    }

    /** [stand] haelt die Vergleichspreise fuer den naechsten Lauf. */
    data class Ergebnis(val treffer: List<Treffer>, val stand: JSONObject)

    fun einstellungen(beobachtung: JSONObject) = Einstellungen(
        an = beobachtung.optBoolean("an", false),
        schwelleCent = beobachtung.optInt("schwelleCent", 100).coerceAtLeast(1),
        auchFallend = beobachtung.optBoolean("auchFallend", false),
    )

    fun karten(beobachtung: JSONObject): List<Karte> {
        val liste = beobachtung.optJSONArray("karten") ?: return emptyList()
        val ergebnis = ArrayList<Karte>(liste.length())
        for (i in 0 until liste.length()) {
            val k = liste.optJSONObject(i) ?: continue
            val id = k.optString("id", "")
            if (id.isEmpty()) continue
            val wahl = if (k.has("wahl") && !k.isNull("wahl")) k.optLong("wahl", 0L).takeIf { it > 0 } else null
            val ziel = k.optJSONObject("ziel")?.let(::ziel)
            ergebnis += Karte(
                id = id,
                baseId = k.optString("baseId", id),
                name = k.optString("name", id),
                anzahl = k.optInt("anzahl", 1).coerceAtLeast(if (ziel == null) 1 else 0),
                wahl = wahl,
                ziel = ziel,
            )
        }
        return ergebnis
    }

    private fun ziel(j: JSONObject): Ziel? {
        fun cent(name: String) = j.optInt(name, 0).takeIf { it > 0 }
        return Ziel(cent("u"), cent("o"), cent("ab")).takeIf { it.unter != null || it.ueber != null }
    }

    /** Gibt es etwas zu pruefen? Zielpreise gelten auch bei ausgeschaltetem Preisalarm. */
    fun aktiv(beobachtung: JSONObject): Boolean =
        einstellungen(beobachtung).an || karten(beobachtung).any { it.ziel != null }

    /** versions.json wird nur gebraucht, wenn irgendwo eine Version gewaehlt ist. */
    fun brauchtVersionen(karten: List<Karte>) = karten.any { it.wahl != null }

    /**
     * Kennung der beobachteten Karten samt Versionswahl. Steht sie anders im Stand, hat
     * sich die Sammlung geaendert - dann bekommen neue Karten ihren ersten Preis, auch wenn
     * es noch keinen neuen Preisstand gibt.
     */
    fun basis(karten: List<Karte>): String =
        karten.joinToString("|") { k ->
            "${k.id}:${k.wahl ?: 0}" + (k.ziel?.let { ":${it.kennung}:${if (k.anzahl == 0) "x" else ""}" } ?: "")
        }.hashCode().toString()

    /**
     * Preis in Cent, oder null.
     *
     * [preise]: das Objekt "prices" aus prices.json (Euro je Karten-ID).
     * [versionen]: das Objekt "versionen" aus versions.json (je Nummer `[[idProduct,
     * idExpansion, Cent, Motive?, "Kartenteil"?, V?], ...]`). Gelesen werden nur die ersten
     * drei Stellen - die Adressteile seit v0.16.1 braucht der Preisalarm nicht.
     */
    fun preisVon(k: Karte, preise: JSONObject?, versionen: JSONObject?): Int? {
        if (k.wahl != null && versionen != null) {
            val liste = versionen.optJSONArray(k.baseId.uppercase(Locale.ROOT))
            if (liste != null) {
                for (i in 0 until liste.length()) {
                    val e = liste.optJSONArray(i) ?: continue
                    if (e.length() >= 3 && e.optLong(0) == k.wahl) {
                        val cent = e.optInt(2, 0)
                        if (cent > 0) return cent
                    }
                }
            }
            // Gewaehlte Version gibt es nicht mehr: wie die App auf den Tagespreis zurueck
        }
        if (preise == null || !preise.has(k.id)) return null
        val euro = preise.optDouble(k.id, Double.NaN)
        if (euro.isNaN() || euro <= 0) return null
        return (euro * 100).roundToInt()
    }

    /**
     * Vergleicht die neuen Preise mit dem Vergleichspreis jeder Karte.
     *
     * Vergleichspreis ist der Preis beim Einschalten des Alarms bzw. bei der letzten Meldung
     * der Karte - nicht der des Vortags. Cardmarkets Trendpreis steigt meist ueber mehrere
     * Tage (0,20 -> 0,60 -> 1,10 -> 1,40 EUR). Ein Tagesvergleich haette bei 1 EUR Schwelle
     * nie gemeldet, obwohl die Karte um 1,20 EUR teurer wurde.
     *
     * Werden nur Anstiege gemeldet, rutscht der Vergleichspreis mit nach unten, wenn die Karte
     * faellt: Erholt sie sich danach um die Schwelle, ist das ein Anstieg - gemessen vom Tief,
     * nicht vom alten Hoch. Werden auch Rueckgaenge gemeldet, bleibt er bis zur Meldung stehen.
     *
     * Karten ohne Vergleichspreis - neu in der Sammlung - bekommen nur ihren ersten. Ebenso
     * eine Karte, fuer die der Nutzer inzwischen eine andere Version gewaehlt hat: Der Sprung
     * von 0,20 auf 74 EUR waere sonst ein Alarm, obwohl sich am Markt nichts bewegt hat. Eine
     * Karte ohne heutigen Preis behaelt ihren Vergleichspreis.
     *
     * Zielpreise laufen daneben und unabhaengig davon, ob der Alarm an ist ([zielPruefen]). Hat
     * eine Karte ihr Ziel erreicht, ist das ihre Meldung - nicht noch eine zweite ueber die
     * Aenderung.
     *
     * Stand: `{asOf, basis, preise:{id:Cent}, seit:{id:Datum}, wahl:{id:idProduct},
     * ziele:{id:{k, l, p}}}`. Fehlt `seit` - so schreibt ihn die App beim Einschalten -, gilt fuer
     * alle Karten `asOf`.
     */
    fun vergleichen(
        karten: List<Karte>,
        alterStand: JSONObject?,
        asOf: String,
        preise: JSONObject?,
        versionen: JSONObject?,
        einstellungen: Einstellungen,
    ): Ergebnis {
        val altePreise = alterStand?.optJSONObject("preise")
        val alteSeit = alterStand?.optJSONObject("seit")
        val alteWahl = alterStand?.optJSONObject("wahl")
        val alteZiele = alterStand?.optJSONObject("ziele")
        val standDatum = alterStand?.optString("asOf", "")?.takeIf { it.isNotEmpty() }
        val neuePreise = JSONObject()
        val neueSeit = JSONObject()
        val neueWahl = JSONObject()
        val neueZiele = JSONObject()
        val treffer = ArrayList<Treffer>()
        val gesehen = HashSet<String>()
        for (k in karten) {
            if (!gesehen.add(k.id)) continue
            val heute = preisVon(k, preise, versionen)
            val zielTreffer = k.ziel?.let { zielPruefen(k, it, heute, alteZiele, neueZiele, standDatum) }
            if (zielTreffer != null) treffer += zielTreffer
            if (!einstellungen.an || k.anzahl == 0) continue
            if (k.wahl != null) neueWahl.put(k.id, k.wahl)
            val gleicheWahl = (alteWahl?.optLong(k.id, 0L) ?: 0L) == (k.wahl ?: 0L)
            val vergleich = if (gleicheWahl) altePreise?.optInt(k.id, 0)?.takeIf { it > 0 } else null
            val vergleichSeit = if (vergleich == null) null
                else alteSeit?.optString(k.id, "")?.takeIf { it.isNotEmpty() } ?: standDatum
            val merken = { cent: Int, datum: String? ->
                neuePreise.put(k.id, cent)
                if (datum != null) neueSeit.put(k.id, datum)
            }
            when {
                heute == null -> if (vergleich != null) merken(vergleich, vergleichSeit)
                vergleich == null -> merken(heute, asOf)
                else -> {
                    val d = heute - vergleich
                    val gestiegen = d >= einstellungen.schwelleCent
                    val gefallen = einstellungen.auchFallend && -d >= einstellungen.schwelleCent
                    when {
                        gestiegen || gefallen -> {
                            if (zielTreffer == null) treffer += Treffer(k, vergleich, heute, vergleichSeit)
                            merken(heute, asOf)
                        }
                        // Nur Anstiege gemeldet: ab dem Tief messen
                        !einstellungen.auchFallend && heute < vergleich -> merken(heute, asOf)
                        else -> merken(vergleich, vergleichSeit)
                    }
                }
            }
        }
        treffer.sortWith(
            compareByDescending<Treffer> { it.istZiel }.thenByDescending { abs(it.differenz) }.thenBy { it.karte.id }
        )
        val stand = JSONObject()
            .put("asOf", asOf)
            .put("basis", basis(karten))
            .put("preise", neuePreise)
            .put("seit", neueSeit)
            .put("wahl", neueWahl)
            .put("ziele", neueZiele)
        return Ergebnis(treffer, stand)
    }

    /**
     * Prueft den Zielpreis einer Karte. Gemeldet wird der Schritt ueber die Grenze, nicht der
     * Zustand: Bleibt die Karte darunter, kommt keine zweite Meldung; steigt sie und faellt sie
     * wieder, schon.
     *
     * Bei der ersten Pruefung nach dem Setzen zaehlt der Preis beim Setzen ([Ziel.ab]). War das
     * Ziel da schon erreicht, weiss es der Nutzer - die App sagt es ihm im selben Moment.
     *
     * Stand je Karte: `k` Kennung des Ziels, `l` letzte Lage, `p` letzter Preis.
     */
    private fun zielPruefen(
        k: Karte, ziel: Ziel, heute: Int?, alt: JSONObject?, neu: JSONObject, standDatum: String?,
    ): Treffer? {
        val bisher = alt?.optJSONObject(k.id)?.takeIf { it.optString("k", "") == ziel.kennung }
        if (heute == null) {
            if (bisher != null) neu.put(k.id, bisher)
            return null
        }
        val lage = ziel.lage(heute)
        neu.put(k.id, JSONObject().put("k", ziel.kennung).put("l", lage).put("p", heute))
        val alteLage = bisher?.optString("l", "") ?: ziel.ab?.let(ziel::lage) ?: ""
        if (lage.isEmpty() || lage == alteLage) return null
        val vorher = bisher?.optInt("p", 0)?.takeIf { it > 0 }
        return Treffer(k, vorher ?: ziel.ab ?: heute, heute, if (vorher == null) null else standDatum, lage)
    }

    // ------------------------------------------------------------------ Texte

    /** "1.234,56 €" */
    fun euro(cent: Int): String = String.format(Locale.GERMANY, "%,.2f €", cent / 100.0)

    /** "+2,50 €" bzw. "−2,50 €" (echtes Minuszeichen) */
    fun mitVorzeichen(cent: Int): String = (if (cent >= 0) "+" else "\u2212") + euro(abs(cent))

    /** "2026-12-18" -> "18.12." */
    fun datumKurz(iso: String?): String? {
        if (iso.isNullOrEmpty()) return null
        val t = iso.split("-")
        return if (t.size == 3) "${t[2]}.${t[1]}." else iso
    }

    /** "höchstens 4,00 €" bzw. "mindestens 10,00 €" */
    private fun zielText(t: Treffer) = "${if (t.lage == "u") "höchstens" else "mindestens"} ${euro(t.grenze)}"

    fun titel(treffer: List<Treffer>): String {
        val ziele = treffer.filter { it.istZiel }
        if (ziele.isNotEmpty()) {
            val anfang = if (ziele.size == 1) {
                "Zielpreis erreicht: ${ziele[0].karte.name} ${euro(ziele[0].jetzt)}"
            } else {
                "${ziele.size} Zielpreise erreicht"
            }
            val rest = treffer.size - ziele.size
            return if (rest == 0) anfang else "$anfang · $rest weitere ${if (rest == 1) "Preisänderung" else "Preisänderungen"}"
        }
        if (treffer.size == 1) {
            val t = treffer[0]
            return "${t.karte.name} ${if (t.differenz > 0) "ist teurer geworden" else "ist günstiger geworden"}: ${mitVorzeichen(t.differenz)}"
        }
        val hoch = treffer.count { it.differenz > 0 }
        val runter = treffer.size - hoch
        return when {
            runter == 0 -> "$hoch Karten deiner Sammlung sind teurer geworden"
            hoch == 0 -> "$runter Karten deiner Sammlung sind günstiger geworden"
            else -> "Preisalarm: $hoch Karten teurer, $runter günstiger"
        }
    }

    private fun seitText(t: Treffer) = datumKurz(t.seit)?.let { " seit $it" } ?: ""

    /** Eine Zeile je Karte: "Edward.Newgate (OP17-040) +2,50 € · 0,20 € → 2,70 € seit 15.12. · 2×" */
    fun zeile(t: Treffer): String {
        if (t.istZiel) return "${t.karte.name} (${t.karte.baseId}) ${euro(t.jetzt)} · Ziel: ${zielText(t)}"
        val anzahl = if (t.karte.anzahl > 1) " · ${t.karte.anzahl}×" else ""
        return "${t.karte.name} (${t.karte.baseId}) ${mitVorzeichen(t.differenz)} · " +
            "${euro(t.vorher)} → ${euro(t.jetzt)}${seitText(t)}$anzahl"
    }

    /** Kurztext unter dem Titel. */
    fun text(treffer: List<Treffer>): String {
        val t = treffer[0]
        if (t.istZiel) {
            if (treffer.size > 1) return zeile(t)
            val weg = if (t.differenz == 0) "" else "${euro(t.vorher)} → "
            return "${t.karte.baseId}: $weg${euro(t.jetzt)} · dein Ziel: ${zielText(t)}"
        }
        if (treffer.size == 1) {
            val anzahl = if (t.karte.anzahl > 1) " · du hast ${t.karte.anzahl}×" else ""
            return "${t.karte.baseId}: ${euro(t.vorher)} → ${euro(t.jetzt)}${seitText(t)}$anzahl"
        }
        return "Größte Änderung: ${zeile(t)}"
    }

    /** Haengt die Treffer vorn an die gespeicherten Meldungen an, hoechstens [max] Stueck. */
    fun meldungen(alt: JSONObject?, treffer: List<Treffer>, asOf: String, max: Int = 100): JSONObject {
        val liste = JSONArray()
        for (t in treffer) {
            if (liste.length() >= max) break
            liste.put(
                JSONObject()
                    .put("datum", asOf)
                    .put("seit", t.seit ?: "")
                    .put("id", t.karte.id)
                    .put("name", t.karte.name)
                    .put("vorher", t.vorher)
                    .put("jetzt", t.jetzt)
                    .put("anzahl", t.karte.anzahl)
                    .also { if (t.istZiel) it.put("lage", t.lage).put("grenze", t.grenze) }
            )
        }
        val bisher = alt?.optJSONArray("meldungen")
        if (bisher != null) {
            for (i in 0 until bisher.length()) {
                if (liste.length() >= max) break
                bisher.optJSONObject(i)?.let { liste.put(it) }
            }
        }
        return JSONObject().put("meldungen", liste)
    }
}
