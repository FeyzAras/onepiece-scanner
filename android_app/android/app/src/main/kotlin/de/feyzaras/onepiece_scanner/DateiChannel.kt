package de.feyzaras.onepiece_scanner

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.annotation.TargetApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Legt Exporte im Download-Ordner ab - wie ein Browser-Download.
 *
 * Ueber den MediaStore (ab Android 10): keine Berechtigung, keine Dateiauswahl, die Datei
 * erscheint sofort in "Downloads" und in der Dateien-App. Vorher braeuchte es die
 * Speicher-Berechtigung; dort bleibt der Teilen-Dialog (Antwort "ALT").
 */
object DateiChannel {
    private const val CHANNEL = "de.feyzaras.onepiece_scanner/dateien"
    private val main = Handler(Looper.getMainLooper())

    fun register(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "speichern" -> {
                    val name = call.argument<String>("name")
                    val mime = call.argument<String>("mime") ?: "application/octet-stream"
                    val bytes = call.argument<ByteArray>("bytes")
                    when {
                        name == null || bytes == null -> result.error("ARG", "Name oder Inhalt fehlt", null)
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ->
                            result.error("ALT", "Speichern in Downloads erst ab Android 10", null)
                        else -> Thread {
                            try {
                                val (tatsaechlich, uri) = speichern(app, name, mime, bytes)
                                main.post { result.success(mapOf("name" to tatsaechlich, "uri" to uri.toString())) }
                            } catch (e: Exception) {
                                main.post { result.error("SPEICHERN", e.message ?: e.javaClass.simpleName, null) }
                            }
                        }.start()
                    }
                }
                "oeffnen" -> {
                    val uri = call.argument<String>("uri")
                    val mime = call.argument<String>("mime") ?: "*/*"
                    if (uri.isNullOrEmpty()) {
                        result.success(false)
                    } else {
                        try {
                            app.startActivity(
                                Intent(Intent.ACTION_VIEW)
                                    .setDataAndType(Uri.parse(uri), mime)
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.success(false)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Schreibt die Datei. Erst "ausstehend" anlegen, dann fuellen, dann freigeben - so sieht
     * niemand eine halbe Datei, und bei einem Fehler wird der Eintrag wieder entfernt.
     */
    @TargetApi(Build.VERSION_CODES.Q)
    private fun speichern(context: Context, name: String, mime: String, bytes: ByteArray): Pair<String, Uri> {
        val resolver = context.contentResolver
        val werte = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, werte)
            ?: throw IllegalStateException("Der Download-Ordner ist nicht beschreibbar")
        try {
            val ausgabe = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("Die Datei liess sich nicht anlegen")
            ausgabe.use { it.write(bytes) }
            werte.clear()
            werte.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, werte, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        // Gibt es den Namen schon, vergibt Android einen neuen ("... (1).csv")
        val tatsaechlich = resolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: name
        return tatsaechlich to uri
    }
}
