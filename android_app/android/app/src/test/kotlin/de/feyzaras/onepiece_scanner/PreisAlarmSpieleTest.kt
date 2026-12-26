package de.feyzaras.onepiece_scanner

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PreisAlarmSpieleTest {
    @Test
    fun `One Piece behaelt Ordner, Ziel, Nummer und Adresse`() {
        val op = PreisAlarmSpiele.finde("op")
        // Wer den Alarm schon an hat, darf nach dem Update nichts verlieren
        assertEquals("", op.ordner)
        assertEquals("preisaenderungen", op.ziel)
        assertEquals(4201, op.mitteilung)
        assertEquals("https://raw.githubusercontent.com/FeyzAras/onepiece-scanner/master/docs/data/prices.json", op.preise)
    }

    @Test
    fun `jedes Spiel hat eigenen Ordner, eigenes Ziel und eigene Nummer`() {
        val alle = PreisAlarmSpiele.alle
        assertEquals(listOf("op", "mtg", "pkm", "lor", "fw", "ff"), alle.map { it.id })
        assertEquals(alle.size, alle.map { it.ordner }.toSet().size)
        assertEquals(alle.size, alle.map { it.ziel }.toSet().size)
        assertEquals(alle.size, alle.map { it.mitteilung }.toSet().size)
        // 4202 fragt nach der Erlaubnis
        assertTrue(alle.none { it.mitteilung == 4202 })
        assertEquals("preisaenderungen:mtg", PreisAlarmSpiele.finde("mtg").ziel)
    }

    @Test
    fun `Versionen nur, wo die App sie anbietet`() {
        assertNull(PreisAlarmSpiele.finde("mtg").versionen)
        assertTrue(PreisAlarmSpiele.finde("fw").versionen!!.endsWith("/daten/fw/versionen.json.gz"))
    }

    @Test
    fun `unbekannte Kennung ist One Piece`() {
        assertEquals("op", PreisAlarmSpiele.finde(null).id)
        assertEquals("op", PreisAlarmSpiele.finde("xyz").id)
    }

    @Test
    fun `Foil und normale Fassung werden getrennt verglichen`() {
        val beobachtung = JSONObject().put("an", true).put("schwelleCent", 100).put(
            "karten",
            JSONArray(
                listOf(
                    JSONObject().put("id", "NEO-266").put("baseId", "NEO-266").put("name", "Boseiju").put("anzahl", 1),
                    JSONObject().put("id", "NEO-266-FOIL").put("baseId", "NEO-266").put("name", "Boseiju").put("anzahl", 1),
                ),
            ),
        )
        val stand = JSONObject().put("asOf", "2026-12-25")
            .put("preise", JSONObject().put("NEO-266", 3000).put("NEO-266-FOIL", 4000))
        val heute = JSONObject().put("NEO-266", 30.2).put("NEO-266-FOIL", 45.0)
        val r = PreisAlarmLogik.vergleichen(
            PreisAlarmLogik.karten(beobachtung), stand, "2026-12-26", heute, null, PreisAlarmLogik.einstellungen(beobachtung),
        )
        assertEquals(listOf("NEO-266-FOIL"), r.treffer.map { it.karte.id })
    }
}
