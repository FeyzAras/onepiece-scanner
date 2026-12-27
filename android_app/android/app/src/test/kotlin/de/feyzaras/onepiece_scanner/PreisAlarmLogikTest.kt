package de.feyzaras.onepiece_scanner

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Die Rechnung des Preisalarms. Laeuft ohne Geraet:
 *   cd android_app/android && ./gradlew :app:testDebugUnitTest
 *
 * Ein Fehler hier faellt auf dem Handy nie auf - es kommt dann einfach keine Mitteilung.
 */
class PreisAlarmLogikTest {
    private fun beobachtung(vararg karten: JSONObject, schwelleCent: Int = 100, auchFallend: Boolean = false) =
        JSONObject()
            .put("an", true)
            .put("schwelleCent", schwelleCent)
            .put("auchFallend", auchFallend)
            .put("karten", JSONArray(karten.toList()))

    private fun karte(id: String, anzahl: Int = 1, wahl: Long? = null, name: String = "Karte $id") =
        JSONObject().put("id", id).put("baseId", id.replace(Regex("-ALT\\d*$"), "")).put("name", name)
            .put("anzahl", anzahl).also { if (wahl != null) it.put("wahl", wahl) }

    /** Ein Stand wie ihn die App beim Einschalten schreibt: ohne Datum je Karte. */
    private fun stand(asOf: String, vararg preise: Pair<String, Int>) =
        JSONObject().put("asOf", asOf).put("preise", JSONObject().also { p -> preise.forEach { p.put(it.first, it.second) } })

    private fun preise(vararg preise: Pair<String, Double>) =
        JSONObject().also { p -> preise.forEach { p.put(it.first, it.second) } }

    private fun JSONObject.preis(id: String) = getJSONObject("preise").getInt(id)
    private fun JSONObject.seit(id: String) = getJSONObject("seit").getString(id)

    /** Laesst den Alarm ueber mehrere Tage laufen und sammelt alle Treffer ein. */
    private fun tage(
        b: JSONObject,
        start: JSONObject,
        vararg tage: Pair<String, JSONObject>,
    ): Pair<List<PreisAlarmLogik.Treffer>, JSONObject> {
        val k = PreisAlarmLogik.karten(b)
        val e = PreisAlarmLogik.einstellungen(b)
        var stand = start
        val alle = ArrayList<PreisAlarmLogik.Treffer>()
        for ((asOf, p) in tage) {
            val r = PreisAlarmLogik.vergleichen(k, stand, asOf, p, null, e)
            alle += r.treffer
            stand = r.stand
        }
        return alle to stand
    }

    @Test
    fun `Anstieg ab der Schwelle wird gemeldet, darunter nicht`() {
        val b = beobachtung(karte("OP17-040"), karte("OP01-001"), karte("OP02-002"))
        val e = PreisAlarmLogik.vergleichen(
            PreisAlarmLogik.karten(b),
            stand("2026-12-18", "OP17-040" to 20, "OP01-001" to 500, "OP02-002" to 100),
            "2026-12-19",
            preise("OP17-040" to 1.20, "OP01-001" to 5.99, "OP02-002" to 0.50),
            null,
            PreisAlarmLogik.einstellungen(b),
        )
        assertEquals(listOf("OP17-040"), e.treffer.map { it.karte.id })
        assertEquals(100, e.treffer[0].differenz)
        // Stand ohne Datum je Karte: Vergleichspreis gilt ab dessen asOf
        assertEquals("2026-12-18", e.treffer[0].seit)
        assertEquals("2026-12-19", e.stand.getString("asOf"))
        // Gemeldet: der neue Preis wird Vergleichspreis
        assertEquals(120, e.stand.preis("OP17-040"))
        assertEquals("2026-12-19", e.stand.seit("OP17-040"))
        // Knapp darunter: der alte bleibt, damit sich weitere Anstiege aufaddieren
        assertEquals(500, e.stand.preis("OP01-001"))
        assertEquals("2026-12-18", e.stand.seit("OP01-001"))
        // Gefallen, und nur Anstiege werden gemeldet: ab dem Tief messen
        assertEquals(50, e.stand.preis("OP02-002"))
        assertEquals("2026-12-19", e.stand.seit("OP02-002"))
    }

    @Test
    fun `Anstieg ueber mehrere Tage wird zusammengezaehlt`() {
        // Cardmarkets Trendpreis klettert meist ueber Tage - kein Tag allein reicht fuer 1 EUR
        val b = beobachtung(karte("OP05-100"))
        val (treffer, ende) = tage(
            b,
            stand("2026-12-15", "OP05-100" to 20),
            "2026-12-16" to preise("OP05-100" to 0.60),
            "2026-12-17" to preise("OP05-100" to 1.10),
            "2026-12-18" to preise("OP05-100" to 1.40),
            "2026-12-19" to preise("OP05-100" to 1.50),
        )
        val t = treffer.single()
        assertEquals(20, t.vorher)
        assertEquals(140, t.jetzt)
        assertEquals("2026-12-15", t.seit)
        // Danach zaehlt der gemeldete Preis - 1,50 EUR ist nur 0,10 EUR mehr
        assertEquals(140, ende.preis("OP05-100"))
        assertEquals("2026-12-18", ende.seit("OP05-100"))
    }

    @Test
    fun `nur Anstiege - nach einem Rueckgang wird ab dem Tief gemessen`() {
        val b = beobachtung(karte("OP09-118"))
        val (treffer, _) = tage(
            b,
            stand("2026-12-15", "OP09-118" to 500),
            "2026-12-16" to preise("OP09-118" to 2.00),
            "2026-12-17" to preise("OP09-118" to 2.40),
            "2026-12-18" to preise("OP09-118" to 3.20),
        )
        val t = treffer.single()
        assertEquals(200, t.vorher)
        assertEquals(320, t.jetzt)
        assertEquals("2026-12-16", t.seit)
    }

    @Test
    fun `mit Rueckgaengen bleibt der Vergleichspreis bis zur Meldung stehen`() {
        val b = beobachtung(karte("OP09-118"), auchFallend = true)
        val (treffer, ende) = tage(
            b,
            stand("2026-12-15", "OP09-118" to 500),
            "2026-12-16" to preise("OP09-118" to 4.50),
            "2026-12-17" to preise("OP09-118" to 3.90),
            "2026-12-18" to preise("OP09-118" to 4.80),
        )
        val t = treffer.single()
        assertEquals(500, t.vorher)
        assertEquals(390, t.jetzt)
        assertEquals("2026-12-15", t.seit)
        // 3,90 -> 4,80 ist weniger als 1 EUR: keine zweite Meldung, 3,90 bleibt Vergleich
        assertEquals(390, ende.preis("OP09-118"))
    }

    @Test
    fun `Rueckgang nur, wenn eingestellt`() {
        val ohne = beobachtung(karte("OP01-001"))
        val mit = beobachtung(karte("OP01-001"), auchFallend = true)
        val alt = stand("2026-12-18", "OP01-001" to 800)
        val neu = preise("OP01-001" to 5.00)
        val k = PreisAlarmLogik.karten(ohne)
        assertTrue(PreisAlarmLogik.vergleichen(k, alt, "x", neu, null, PreisAlarmLogik.einstellungen(ohne)).treffer.isEmpty())
        val e = PreisAlarmLogik.vergleichen(k, alt, "x", neu, null, PreisAlarmLogik.einstellungen(mit))
        assertEquals(-300, e.treffer.single().differenz)
    }

    @Test
    fun `neue Karte bekommt nur ihren ersten Stand, keine Meldung`() {
        val b = beobachtung(karte("OP18-001"))
        val e = PreisAlarmLogik.vergleichen(
            PreisAlarmLogik.karten(b), stand("2026-12-18"), "2026-12-19", preise("OP18-001" to 50.0), null,
            PreisAlarmLogik.einstellungen(b),
        )
        assertTrue(e.treffer.isEmpty())
        assertEquals(5000, e.stand.preis("OP18-001"))
        assertEquals("2026-12-19", e.stand.seit("OP18-001"))
    }

    @Test
    fun `ohne heutigen Preis bleibt der alte Stand erhalten`() {
        val b = beobachtung(karte("OP01-001"))
        val e = PreisAlarmLogik.vergleichen(
            PreisAlarmLogik.karten(b), stand("2026-12-18", "OP01-001" to 300), "2026-12-19", preise(), null,
            PreisAlarmLogik.einstellungen(b),
        )
        assertTrue(e.treffer.isEmpty())
        assertEquals(300, e.stand.preis("OP01-001"))
        assertEquals("2026-12-18", e.stand.seit("OP01-001"))
    }

    @Test
    fun `gewaehlte Version zaehlt mit ihrem Preis aus versions json`() {
        val b = beobachtung(karte("OP17-040", wahl = 900001))
        val versionen = JSONObject().put(
            "OP17-040",
            JSONArray()
                .put(JSONArray(listOf(904022, 5229, 16, JSONArray(listOf(0)))))
                .put(JSONArray(listOf(900001, 6723, 7446)))
        )
        val k = PreisAlarmLogik.karten(b)
        assertTrue(PreisAlarmLogik.brauchtVersionen(k))
        assertEquals(7446, PreisAlarmLogik.preisVon(k[0], preise("OP17-040" to 0.16), versionen))
        // Gibt es die Version nicht mehr, gilt wie in der App der Tagespreis
        val weg = PreisAlarmLogik.karten(beobachtung(karte("OP17-040", wahl = 1)))[0]
        assertEquals(16, PreisAlarmLogik.preisVon(weg, preise("OP17-040" to 0.16), versionen))
    }

    @Test
    fun `Eintraege mit Adressteilen seit v0 16 1 liefern denselben Preis`() {
        val b = beobachtung(karte("OP17-119", wahl = 923824))
        val versionen = JSONObject().put(
            "OP17-119",
            JSONArray()
                .put(JSONArray(listOf(904148, 6492, 788, JSONArray(listOf(0)), "Loki-OP17-119", 1)))
                .put(JSONArray(listOf(904995, 6723, 149, JSONArray(), "Loki-OP17-119")))
                .put(JSONArray(listOf(923824, 6772, 31473, JSONArray(listOf(3)), "Loki-OP17-119", 2)))
        )
        val k = PreisAlarmLogik.karten(b)
        assertEquals(31473, PreisAlarmLogik.preisVon(k[0], preise("OP17-119" to 7.88), versionen))
        val ohneMotiv = PreisAlarmLogik.karten(beobachtung(karte("OP17-119", wahl = 904995)))[0]
        assertEquals(149, PreisAlarmLogik.preisVon(ohneMotiv, preise("OP17-119" to 7.88), versionen))
    }

    @Test
    fun `ohne gewaehlte Version wird versions json nicht gebraucht`() {
        assertFalse(PreisAlarmLogik.brauchtVersionen(PreisAlarmLogik.karten(beobachtung(karte("OP01-001")))))
    }

    @Test
    fun `andere Version gewaehlt ist kein Preissprung, sondern ein neuer Anfang`() {
        val versionen = JSONObject().put("OP17-040", JSONArray().put(JSONArray(listOf(900001, 6723, 7446))))
        val b = beobachtung(karte("OP17-040", wahl = 900001))
        val k = PreisAlarmLogik.karten(b)
        // Der alte Stand stammt noch von der automatischen Version (0,20 EUR)
        val e = PreisAlarmLogik.vergleichen(
            k, stand("2026-12-18", "OP17-040" to 20), "2026-12-19", preise("OP17-040" to 0.20), versionen,
            PreisAlarmLogik.einstellungen(b),
        )
        assertTrue(e.treffer.isEmpty())
        assertEquals(7446, e.stand.preis("OP17-040"))
        assertEquals(900001L, e.stand.getJSONObject("wahl").getLong("OP17-040"))
        // Am Tag darauf wird mit der gewaehlten Version weiterverglichen
        val versionenMorgen = JSONObject().put("OP17-040", JSONArray().put(JSONArray(listOf(900001, 6723, 8000))))
        val morgen = PreisAlarmLogik.vergleichen(
            k, e.stand, "2026-12-20", preise("OP17-040" to 0.20), versionenMorgen, PreisAlarmLogik.einstellungen(b),
        )
        assertEquals(554, morgen.treffer.single().differenz)
        assertEquals("2026-12-19", morgen.treffer.single().seit)
    }

    @Test
    fun `Kennung der Sammlung aendert sich mit Karten und Versionswahl`() {
        val a = PreisAlarmLogik.karten(beobachtung(karte("OP01-001"), karte("OP02-002")))
        val b = PreisAlarmLogik.karten(beobachtung(karte("OP01-001"), karte("OP02-002", wahl = 5)))
        val c = PreisAlarmLogik.karten(beobachtung(karte("OP01-001")))
        assertEquals(PreisAlarmLogik.basis(a), PreisAlarmLogik.basis(PreisAlarmLogik.karten(beobachtung(karte("OP01-001"), karte("OP02-002")))))
        assertTrue(PreisAlarmLogik.basis(a) != PreisAlarmLogik.basis(b))
        assertTrue(PreisAlarmLogik.basis(a) != PreisAlarmLogik.basis(c))
        val e = PreisAlarmLogik.vergleichen(a, null, "2026-12-19", preise("OP01-001" to 1.0), null, PreisAlarmLogik.einstellungen(beobachtung()))
        assertEquals(PreisAlarmLogik.basis(a), e.stand.getString("basis"))
        assertTrue(e.treffer.isEmpty())
    }

    @Test
    fun `Treffer nach Groesse der Aenderung, Texte auf Deutsch`() {
        val b = beobachtung(karte("OP01-001", anzahl = 2, name = "Roronoa Zoro"), karte("OP17-040", name = "Edward.Newgate"))
        val e = PreisAlarmLogik.vergleichen(
            PreisAlarmLogik.karten(b),
            stand("2026-12-18", "OP01-001" to 100, "OP17-040" to 20),
            "2026-12-19",
            preise("OP01-001" to 2.10, "OP17-040" to 123456.78),
            null,
            PreisAlarmLogik.einstellungen(b),
        )
        assertEquals(listOf("OP17-040", "OP01-001"), e.treffer.map { it.karte.id })
        assertEquals("2 Karten deiner Sammlung sind teurer geworden", PreisAlarmLogik.titel(e.treffer))
        assertEquals("+123.456,58 €", PreisAlarmLogik.mitVorzeichen(e.treffer[0].differenz))
        assertEquals("Roronoa Zoro (OP01-001) +1,10 € · 1,00 € → 2,10 € seit 18.12. · 2×", PreisAlarmLogik.zeile(e.treffer[1]))
        assertEquals("OP01-001: 1,00 € → 2,10 € seit 18.12. · du hast 2×", PreisAlarmLogik.text(listOf(e.treffer[1])))
        assertEquals(
            "Edward.Newgate ist teurer geworden: +1,10 €",
            PreisAlarmLogik.titel(listOf(e.treffer[1].copy(karte = e.treffer[0].karte)))
        )
        assertEquals("18.12.", PreisAlarmLogik.datumKurz("2026-12-18"))
        assertNull(PreisAlarmLogik.datumKurz(""))
        assertEquals("−2,50 €", PreisAlarmLogik.mitVorzeichen(-250))
    }

    // ------------------------------------------------------------------ Zielpreis

    private fun ziel(unter: Int? = null, ueber: Int? = null, ab: Int? = null) = JSONObject().also {
        if (unter != null) it.put("u", unter)
        if (ueber != null) it.put("o", ueber)
        if (ab != null) it.put("ab", ab)
    }

    private fun JSONObject.mitZiel(z: JSONObject) = put("ziel", z)

    @Test
    fun `Zielpreis - gemeldet wird der Schritt unter die Grenze, einmal`() {
        // Alarm aus, Karte nicht in der Sammlung: Der Zielpreis gilt trotzdem
        val b = beobachtung(karte("OP01-016", anzahl = 0).mitZiel(ziel(unter = 400, ab = 450))).put("an", false)
        assertTrue(PreisAlarmLogik.aktiv(b))
        val (treffer, _) = tage(
            b, stand("2026-12-15"),
            "2026-12-16" to preise("OP01-016" to 4.20),
            "2026-12-17" to preise("OP01-016" to 4.00),
            "2026-12-18" to preise("OP01-016" to 3.50),
            "2026-12-19" to preise("OP01-016" to 4.10),
            "2026-12-20" to preise("OP01-016" to 3.90),
        )
        assertEquals(listOf(400, 390), treffer.map { it.jetzt })
        assertEquals(listOf(420, 410), treffer.map { it.vorher })
        assertEquals(listOf("u", "u"), treffer.map { it.lage })
        assertEquals("2026-12-16", treffer[0].seit)
        assertEquals(400, treffer[0].grenze)
    }

    @Test
    fun `Zielpreis - schon bei der ersten Pruefung erreicht`() {
        fun erste(z: JSONObject, heute: Double): List<PreisAlarmLogik.Treffer> {
            val b = beobachtung(karte("OP01-016", anzahl = 0).mitZiel(z))
            return tage(b, stand("2026-12-15"), "2026-12-16" to preise("OP01-016" to heute)).first
        }
        // Beim Setzen lag der Preis noch darueber
        val t = erste(ziel(unter = 400, ab = 450), 3.90).single()
        assertEquals(450, t.vorher)
        assertNull(t.seit)
        // Beim Setzen lag er schon darunter: Das hat die App gleich gesagt
        assertTrue(erste(ziel(unter = 400, ab = 380), 3.90).isEmpty())
        // Ohne bekannten Preis beim Setzen ist jeder Treffer neu
        assertEquals(390, erste(ziel(unter = 400), 3.90).single().vorher)
        assertEquals("o", erste(ziel(ueber = 1000, ab = 450), 12.00).single().lage)
    }

    @Test
    fun `Zielpreis - ein Tag ohne Preis vergisst nichts, ein neues Ziel faengt neu an`() {
        val b = beobachtung(karte("OP01-016").mitZiel(ziel(unter = 400, ab = 450)))
        val (treffer, stand) = tage(
            b, stand("2026-12-15"),
            "2026-12-16" to preise("OP01-016" to 3.90),
            "2026-12-17" to preise(),
            "2026-12-18" to preise("OP01-016" to 3.80),
        )
        assertEquals(1, treffer.size)
        // Neues Ziel 3,00 bei einem Preis von 3,80
        val neu = beobachtung(karte("OP01-016").mitZiel(ziel(unter = 300, ab = 380)))
        assertTrue(PreisAlarmLogik.basis(PreisAlarmLogik.karten(b)) != PreisAlarmLogik.basis(PreisAlarmLogik.karten(neu)))
        assertEquals(290, tage(neu, stand, "2026-12-19" to preise("OP01-016" to 2.90)).first.single().jetzt)
    }

    @Test
    fun `Zielpreis und Preisalarm - je Karte nur eine Meldung, der Vergleichspreis geht mit`() {
        val b = beobachtung(
            karte("OP01-016").mitZiel(ziel(ueber = 1000, ab = 800)), karte("OP05-100"), schwelleCent = 100,
        )
        val (treffer, stand) = tage(
            b, stand("2026-12-15", "OP01-016" to 800, "OP05-100" to 100),
            "2026-12-16" to preise("OP01-016" to 11.00, "OP05-100" to 9.00),
        )
        // Zielpreise stehen vorn, auch wenn die andere Aenderung groesser ist
        assertEquals(listOf("OP01-016", "OP05-100"), treffer.map { it.karte.id })
        assertEquals(listOf(true, false), treffer.map { it.istZiel })
        assertEquals(1100, stand.preis("OP01-016"))
        assertEquals("Zielpreis erreicht: Karte OP01-016 11,00 € · 1 weitere Preisänderung", PreisAlarmLogik.titel(treffer))
        assertEquals("Karte OP01-016 (OP01-016) 11,00 € · Ziel: mindestens 10,00 €", PreisAlarmLogik.text(treffer))
    }

    @Test
    fun `Zielpreis - Karten ausserhalb der Sammlung bekommen keinen Vergleichspreis`() {
        val b = beobachtung(karte("OP01-016", anzahl = 0).mitZiel(ziel(unter = 100, ab = 450)))
        val (treffer, stand) = tage(
            b, stand("2026-12-15"),
            "2026-12-16" to preise("OP01-016" to 5.00),
            "2026-12-17" to preise("OP01-016" to 50.00),
        )
        assertTrue(treffer.isEmpty())
        assertFalse(stand.getJSONObject("preise").has("OP01-016"))
    }

    @Test
    fun `Zielpreis - Texte und gespeicherte Meldung`() {
        val k = PreisAlarmLogik.Karte("OP01-016", "OP01-016", "Nami", 0, null, PreisAlarmLogik.Ziel(400, null, 450))
        val t = PreisAlarmLogik.Treffer(k, 450, 390, null, "u")
        assertEquals("Zielpreis erreicht: Nami 3,90 €", PreisAlarmLogik.titel(listOf(t)))
        assertEquals("OP01-016: 4,50 € → 3,90 € · dein Ziel: höchstens 4,00 €", PreisAlarmLogik.text(listOf(t)))
        assertEquals("OP01-016: 3,90 € · dein Ziel: höchstens 4,00 €", PreisAlarmLogik.text(listOf(t.copy(vorher = 390))))
        assertEquals("2 Zielpreise erreicht", PreisAlarmLogik.titel(listOf(t, t)))
        val m = PreisAlarmLogik.meldungen(null, listOf(t), "2026-12-19").getJSONArray("meldungen").getJSONObject(0)
        assertEquals("u", m.getString("lage"))
        assertEquals(400, m.getInt("grenze"))
        val ohne = PreisAlarmLogik.meldungen(null, listOf(t.copy(lage = "")), "x").getJSONArray("meldungen").getJSONObject(0)
        assertFalse(ohne.has("lage"))
    }

    @Test
    fun `nichts zu pruefen ohne Alarm und ohne gueltigen Zielpreis`() {
        assertFalse(PreisAlarmLogik.aktiv(beobachtung(karte("OP01-001")).put("an", false)))
        assertFalse(PreisAlarmLogik.aktiv(beobachtung(karte("OP01-001").mitZiel(ziel(ab = 100))).put("an", false)))
        assertTrue(PreisAlarmLogik.aktiv(beobachtung(karte("OP01-001"))))
    }

    @Test
    fun `Meldungen werden vorn angehaengt und begrenzt`() {
        val k = PreisAlarmLogik.Karte("OP01-001", "OP01-001", "Zoro", 1, null)
        val alt = PreisAlarmLogik.meldungen(null, listOf(PreisAlarmLogik.Treffer(k, 100, 300, "2026-12-17")), "2026-12-18")
        val neu = PreisAlarmLogik.meldungen(alt, listOf(PreisAlarmLogik.Treffer(k, 300, 500, "2026-12-18")), "2026-12-19", max = 2)
        val liste = neu.getJSONArray("meldungen")
        assertEquals(2, liste.length())
        assertEquals("2026-12-19", liste.getJSONObject(0).getString("datum"))
        assertEquals("2026-12-18", liste.getJSONObject(0).getString("seit"))
        assertEquals(500, liste.getJSONObject(0).getInt("jetzt"))
        assertEquals("2026-12-18", liste.getJSONObject(1).getString("datum"))
        val knapp = PreisAlarmLogik.meldungen(neu, listOf(PreisAlarmLogik.Treffer(k, 500, 700)), "2026-12-20", max = 1)
        assertEquals(1, knapp.getJSONArray("meldungen").length())
        assertEquals("", knapp.getJSONArray("meldungen").getJSONObject(0).getString("seit"))
    }

    @Test
    fun `kaputte Eintraege in der Beobachtung werden uebersprungen`() {
        val b = JSONObject().put("an", true).put(
            "karten",
            JSONArray().put(JSONObject().put("name", "ohne id")).put("kein Objekt").put(karte("OP01-001", anzahl = 0))
        )
        val k = PreisAlarmLogik.karten(b)
        assertEquals(1, k.size)
        assertEquals(1, k[0].anzahl)
        assertEquals(100, PreisAlarmLogik.einstellungen(JSONObject()).schwelleCent)
        assertFalse(PreisAlarmLogik.einstellungen(JSONObject()).an)
    }
}
