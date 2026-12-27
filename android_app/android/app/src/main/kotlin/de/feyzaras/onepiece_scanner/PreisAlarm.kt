package de.feyzaras.onepiece_scanner

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.lang.ref.WeakReference
import java.util.concurrent.TimeUnit
import java.util.zip.GZIPInputStream

/**
 * Preisalarm: meldet, wenn Karten der Sammlung deutlich teurer (oder guenstiger) werden, und wenn
 * eine Karte ihren Zielpreis erreicht - auch eine, die nicht in der Sammlung liegt.
 *
 * Die Pruefung laeuft als WorkManager-Auftrag alle 6 Stunden, auch bei geschlossener App,
 * und komplett in Kotlin - ohne die Flutter-Seite zu starten. Die App legt dafuer die
 * Karten und Einstellungen in `filesDir/preisalarm/beobachtung.json` ab (preis_alarm.dart);
 * die Pruefung laedt prices.json (und bei gewaehlten Versionen versions.json), vergleicht
 * mit `stand.json` und schreibt, was auffiel, nach `meldungen.json`.
 *
 * Jedes Kartenspiel hat seinen eigenen Alarm mit eigenen Dateien ([PreisAlarmSpiele]): One Piece
 * direkt im Ordner, die anderen in `preisalarm/<kennung>/`. Ein Auftrag prueft alle.
 *
 * Die Preise aendern sich einmal am Tag (GitHub Action). Mit ETag kostet eine Pruefung ohne
 * neuen Stand nur eine leere Antwort.
 */
object PreisAlarm {
    private const val CHANNEL = "de.feyzaras.onepiece_scanner/preisalarm"
    private const val KANAL_ID = "preisalarm"
    private const val ARBEIT = "preisalarm"
    private const val ANFRAGE_ERLAUBNIS = 4202

    const val EXTRA_ZIEL = "ziel"

    private var channel: MethodChannel? = null
    private var activityRef: WeakReference<Activity>? = null
    private var offeneAnfrage: MethodChannel.Result? = null
    private var startZiel: String? = null
    private val main = Handler(Looper.getMainLooper())

    fun ordner(context: Context): File = File(context.filesDir, "preisalarm").apply { mkdirs() }

    fun register(activity: Activity, messenger: BinaryMessenger) {
        activityRef = WeakReference(activity)
        val app = activity.applicationContext
        val ch = MethodChannel(messenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "ordner" -> result.success(ordner(app).absolutePath)
                "planen" -> {
                    try {
                        planen(app, call.argument<Boolean>("an") == true)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("PLANEN", e.message ?: e.javaClass.simpleName, null)
                    }
                }
                "erlaubt" -> result.success(erlaubt(app))
                "anfragen" -> anfragen(result)
                "einstellungen" -> {
                    einstellungenOeffnen(activityRef?.get() ?: app)
                    result.success(null)
                }
                "probe" -> result.success(probe(app, PreisAlarmSpiele.finde(call.argument<String>("spiel"))))
                "startZiel" -> {
                    result.success(startZiel)
                    startZiel = null
                }
                else -> result.notImplemented()
            }
        }
    }

    // ------------------------------------------------------------------ Ziel aus Mitteilung

    /** Beim Start: Wurde die App ueber eine Mitteilung geoeffnet? */
    fun merkeZiel(intent: Intent?) {
        val ziel = intent?.getStringExtra(EXTRA_ZIEL) ?: return
        intent.removeExtra(EXTRA_ZIEL)
        startZiel = ziel
    }

    /** Bei laufender App (singleTop): gleich an Flutter weitergeben. */
    fun neuesZiel(intent: Intent) {
        val ziel = intent.getStringExtra(EXTRA_ZIEL) ?: return
        intent.removeExtra(EXTRA_ZIEL)
        val ch = channel
        if (ch == null) {
            startZiel = ziel
        } else {
            ch.invokeMethod("ziel", ziel)
        }
    }

    // ------------------------------------------------------------------ Erlaubnis

    fun erlaubt(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val nm = context.getSystemService(NotificationManager::class.java) ?: return false
        return nm.areNotificationsEnabled()
    }

    private fun anfragen(result: MethodChannel.Result) {
        val activity = activityRef?.get()
        if (activity == null) {
            result.success(false)
            return
        }
        if (Build.VERSION.SDK_INT < 33 ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(erlaubt(activity))
            return
        }
        // Eine laufende Anfrage beantworten, bevor eine neue beginnt
        offeneAnfrage?.success(false)
        offeneAnfrage = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ANFRAGE_ERLAUBNIS)
    }

    /** Aus MainActivity.onRequestPermissionsResult. */
    fun onErlaubnis(requestCode: Int, grantResults: IntArray) {
        if (requestCode != ANFRAGE_ERLAUBNIS) return
        val ok = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        val offen = offeneAnfrage ?: return
        offeneAnfrage = null
        offen.success(ok)
    }

    private fun einstellungenOeffnen(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
        }
        if (context !is Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (e: Exception) {
            // Ohne Einstellungsseite bleibt der Hinweis in der App
        }
    }

    // ------------------------------------------------------------------ Planung

    fun planen(context: Context, an: Boolean) {
        val wm = WorkManager.getInstance(context)
        if (!an) {
            // Der Auftrag gilt fuer alle Spiele - weg darf er erst, wenn keins mehr den Alarm
            // an oder einen Zielpreis hat. Die App schreibt die Datei, bevor sie hier anruft.
            val nochAn = PreisAlarmSpiele.alle.any { s ->
                lesen(File(ordner(context, s), "beobachtung.json"))?.let(PreisAlarmLogik::aktiv) == true
            }
            if (!nochAn) wm.cancelUniqueWork(ARBEIT)
            return
        }
        val auftrag = PeriodicWorkRequest.Builder(PreisAlarmWorker::class.java, 6, TimeUnit.HOURS)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        // KEEP: Ein schon geplanter Auftrag laeuft im alten Takt weiter. Die Einstellungen
        // liest er bei jedem Lauf frisch aus der Datei.
        wm.enqueueUniquePeriodicWork(ARBEIT, ExistingPeriodicWorkPolicy.KEEP, auftrag)
    }

    // ------------------------------------------------------------------ Pruefung

    private fun ordner(context: Context, spiel: AlarmSpiel): File =
        if (spiel.ordner.isEmpty()) ordner(context) else File(ordner(context), spiel.ordner)

    /** Wirft IOException, wenn das Netz fehlt - dann versucht WorkManager es spaeter erneut. */
    fun pruefen(context: Context) {
        var netz: IOException? = null
        for (spiel in PreisAlarmSpiele.alle) {
            try {
                pruefen(context, spiel)
            } catch (e: IOException) {
                netz = e
            } catch (e: Exception) {
                // Eine kaputte Datei bei einem Spiel darf die anderen nicht aufhalten
            }
        }
        netz?.let { throw it }
    }

    private fun pruefen(context: Context, spiel: AlarmSpiel) {
        val dir = ordner(context, spiel)
        val beobachtung = lesen(File(dir, "beobachtung.json")) ?: return
        if (!PreisAlarmLogik.aktiv(beobachtung)) return
        val einstellungen = PreisAlarmLogik.einstellungen(beobachtung)
        // Bei ausgeschaltetem Alarm zaehlen nur die Karten mit Zielpreis
        val karten = PreisAlarmLogik.karten(beobachtung).filter { einstellungen.an || it.ziel != null }
        if (karten.isEmpty()) return

        val standDatei = File(dir, "stand.json")
        val alterStand = lesen(standDatei)
        // Hat sich die Sammlung seit dem letzten Lauf geaendert, wird die Preisliste auf
        // jeden Fall gelesen, damit neue Karten ihren ersten Preis bekommen
        val bekannt = alterStand != null && alterStand.has("asOf") &&
            alterStand.optString("basis", "") == PreisAlarmLogik.basis(karten)
        val abruf = holen(spiel.preise, if (bekannt) alterStand.optString("etagPreise", "") else null)
        if (abruf.unveraendert) return

        val preiseJson = JSONObject(abruf.text ?: return)
        val asOf = preiseJson.optString("asOf", "")
        if (asOf.isEmpty()) return
        val gleicherStand = alterStand != null && alterStand.optString("asOf", "") == asOf
        if (gleicherStand && bekannt) {
            // Nichts Neues - nur den ETag fuer die naechste Pruefung merken
            if (abruf.etag != null) schreiben(standDatei, alterStand.put("etagPreise", abruf.etag))
            return
        }

        val versionen = if (spiel.versionen != null && PreisAlarmLogik.brauchtVersionen(karten)) {
            holen(spiel.versionen, null).text?.let { JSONObject(it).optJSONObject("versionen") }
        } else {
            null
        }

        val ergebnis = PreisAlarmLogik.vergleichen(
            karten, alterStand, asOf, preiseJson.optJSONObject("prices"), versionen, einstellungen
        )
        if (abruf.etag != null) ergebnis.stand.put("etagPreise", abruf.etag)
        schreiben(standDatei, ergebnis.stand)

        // Auch bei gleichem Preisstand (nur die Sammlung hat sich geaendert) wird gemeldet:
        // Neue Karten bekommen ohnehin nur ihren ersten Vergleichspreis, und ein Treffer hat
        // seinen Vergleichspreis schon im Stand ersetzt - ihn zu verschweigen hiesse, ihn zu
        // verlieren.
        if (ergebnis.treffer.isEmpty()) return
        val meldungenDatei = File(dir, "meldungen.json")
        schreiben(meldungenDatei, PreisAlarmLogik.meldungen(lesen(meldungenDatei), ergebnis.treffer, asOf))
        mitteilen(context, spiel, ergebnis.treffer)
    }

    private class Abruf(val text: String?, val etag: String?, val unveraendert: Boolean)

    private fun holen(adresse: String, etag: String?): Abruf {
        val verbindung = URL(adresse).openConnection() as HttpURLConnection
        try {
            verbindung.connectTimeout = 15_000
            verbindung.readTimeout = 30_000
            verbindung.setRequestProperty("User-Agent", "onepiece-scanner-preisalarm")
            if (!etag.isNullOrEmpty()) verbindung.setRequestProperty("If-None-Match", etag)
            val code = verbindung.responseCode
            if (code == HttpURLConnection.HTTP_NOT_MODIFIED) return Abruf(null, etag, true)
            if (code != HttpURLConnection.HTTP_OK) throw IOException("HTTP $code")
            // Die Dateien der neuen Spiele liegen gepackt auf dem Server
            val strom = verbindung.inputStream.let { if (adresse.endsWith(".gz")) GZIPInputStream(it) else it }
            val text = strom.bufferedReader(Charsets.UTF_8).use { it.readText() }
            return Abruf(text, verbindung.getHeaderField("ETag"), false)
        } finally {
            verbindung.disconnect()
        }
    }

    private fun lesen(datei: File): JSONObject? = try {
        if (datei.exists()) JSONObject(datei.readText(Charsets.UTF_8)) else null
    } catch (e: Exception) {
        null
    }

    /** Erst vollstaendig schreiben, dann umbenennen - nie eine halbe Datei. */
    private fun schreiben(datei: File, inhalt: JSONObject) {
        val zwischen = File(datei.parentFile, "${datei.name}.tmp")
        zwischen.writeText(inhalt.toString(), Charsets.UTF_8)
        if (!zwischen.renameTo(datei)) {
            datei.delete()
            zwischen.renameTo(datei)
        }
    }

    // ------------------------------------------------------------------ Mitteilung

    private fun kanalAnlegen(context: Context, nm: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        // Bei einem vorhandenen Kanal aendert das nur Name und Beschreibung, nicht das, was der
        // Nutzer dafuer eingestellt hat
        val kanal = NotificationChannel(KANAL_ID, "Preisalarm", NotificationManager.IMPORTANCE_DEFAULT)
        kanal.description = "Meldet deutliche Preisänderungen deiner Karten und erreichte Zielpreise"
        nm.createNotificationChannel(kanal)
    }

    private fun bauer(context: Context, spiel: AlarmSpiel): Notification.Builder {
        val oeffnen = Intent(context, MainActivity::class.java)
            .putExtra(EXTRA_ZIEL, spiel.ziel)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        // Eigene Nummer je Spiel, sonst ueberschriebe die eine Mitteilung das Ziel der anderen
        val pending = PendingIntent.getActivity(
            context, spiel.mitteilung, oeffnen,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val bauer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, KANAL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        return bauer
            .setSmallIcon(R.drawable.ic_stat_preisalarm)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setSubText(spiel.name)
    }

    private fun mitteilen(context: Context, spiel: AlarmSpiel, treffer: List<PreisAlarmLogik.Treffer>) {
        if (!erlaubt(context)) return
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        kanalAnlegen(context, nm)
        val text = PreisAlarmLogik.text(treffer)
        val b = bauer(context, spiel)
            .setContentTitle(PreisAlarmLogik.titel(treffer))
            .setContentText(text)
        if (treffer.size > 1) {
            val stil = Notification.InboxStyle()
            treffer.take(6).forEach { stil.addLine(PreisAlarmLogik.zeile(it)) }
            stil.setSummaryText(if (treffer.size > 6) "und ${treffer.size - 6} weitere" else "antippen für alle")
            b.setStyle(stil)
        } else {
            b.setStyle(Notification.BigTextStyle().bigText(text))
        }
        nm.notify(spiel.mitteilung, b.build())
    }

    /** Beispiel-Mitteilung aus den Einstellungen. false, wenn keine erscheinen darf. */
    private fun probe(context: Context, spiel: AlarmSpiel): Boolean {
        if (!erlaubt(context)) return false
        val nm = context.getSystemService(NotificationManager::class.java) ?: return false
        kanalAnlegen(context, nm)
        val beispiel = PreisAlarmLogik.Treffer(
            PreisAlarmLogik.Karte(spiel.beispielNr, spiel.beispielNr, spiel.beispielName, 2, null), 20, 270
        )
        val b = bauer(context, spiel)
            .setContentTitle("Probe: ${PreisAlarmLogik.titel(listOf(beispiel))}")
            .setContentText("So sieht ein Preisalarm aus – das ist nur ein Beispiel.")
            .setStyle(
                Notification.BigTextStyle().bigText(
                    "So sieht ein Preisalarm aus – das ist nur ein Beispiel.\n" + PreisAlarmLogik.zeile(beispiel)
                )
            )
        nm.notify(spiel.mitteilung, b.build())
        return true
    }
}

/** Der Hintergrundauftrag. Fehlt das Netz, versucht WorkManager es spaeter erneut. */
class PreisAlarmWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result = try {
        PreisAlarm.pruefen(applicationContext)
        Result.success()
    } catch (e: IOException) {
        Result.retry()
    } catch (e: Exception) {
        // Kaputte Datei o.ae.: nicht endlos wiederholen, der naechste Takt kommt ohnehin
        Result.success()
    }
}
