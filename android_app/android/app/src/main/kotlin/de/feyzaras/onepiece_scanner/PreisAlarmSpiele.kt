package de.feyzaras.onepiece_scanner

/** Was der Preisalarm je Kartenspiel wissen muss. [id] wie Spiel.id in lib/spiel.dart. */
data class AlarmSpiel(
    val id: String,
    val name: String,
    /** Unterordner in `preisalarm/`. Leer bei One Piece: Dessen Dateien liegen seit v0.13 direkt darin. */
    val ordner: String,
    /** Nummer der Mitteilung - je Spiel eine, damit sie nebeneinander stehen koennen. */
    val mitteilung: Int,
    /** Tagespreise als `{asOf, prices:{id: Euro}}`. Endet die Adresse auf .gz, ist die Datei gepackt. */
    val preise: String,
    /** Cardmarket-Versionen. Null, wo es keine Versionswahl gibt. */
    val versionen: String?,
    val beispielNr: String,
    val beispielName: String,
) {
    /** Was die App nach dem Antippen oeffnet, siehe PreisAlarmKanal.spielZumZiel. */
    val ziel: String get() = if (ordner.isEmpty()) ZIEL_PREISE else "$ZIEL_PREISE:$id"

    companion object {
        const val ZIEL_PREISE = "preisaenderungen"
    }
}

object PreisAlarmSpiele {
    private const val REPO = "https://raw.githubusercontent.com/FeyzAras/onepiece-scanner"

    private fun neu(
        id: String, name: String, mitteilung: Int, beispielNr: String, beispielName: String, versionen: Boolean = false,
    ) = AlarmSpiel(
        id = id,
        name = name,
        ordner = id,
        mitteilung = mitteilung,
        preise = "$REPO/daten/$id/preise.json.gz",
        versionen = if (versionen) "$REPO/daten/$id/versionen.json.gz" else null,
        beispielNr = beispielNr,
        beispielName = beispielName,
    )

    val alle = listOf(
        AlarmSpiel(
            id = "op",
            name = "One Piece",
            ordner = "",
            mitteilung = 4201,
            preise = "$REPO/master/docs/data/prices.json",
            versionen = "$REPO/master/docs/data/versions.json",
            beispielNr = "OP17-040",
            beispielName = "Edward.Newgate",
        ),
        // 4202 ist die Nummer der Berechtigungsanfrage
        neu("mtg", "Magic", 4211, "CMM-396", "Sol Ring"),
        neu("pkm", "Pokémon", 4212, "SV03-125", "Charizard ex"),
        neu("lor", "Lorcana", 4213, "S1-42", "Elsa - Snow Queen"),
        neu("fw", "Dragon Ball", 4214, "FB01-001", "Son Goku", versionen = true),
        neu("ff", "Final Fantasy", 4215, "1-182", "Cloud"),
    )

    /** Ohne oder mit unbekannter Kennung: One Piece. */
    fun finde(id: String?): AlarmSpiel = alle.firstOrNull { it.id == id } ?: alle.first()
}
