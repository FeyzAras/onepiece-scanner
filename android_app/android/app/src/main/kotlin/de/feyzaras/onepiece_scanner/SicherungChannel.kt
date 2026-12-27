package de.feyzaras.onepiece_scanner

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import java.lang.ref.WeakReference
import java.util.concurrent.Executors

/**
 * Ordner fuer die automatische Sicherung (App: lib/sicherung.dart).
 *
 * Der Nutzer waehlt den Ordner im Auswahldialog von Android; damit darf die App genau dort
 * schreiben, ohne Speicher-Berechtigung, und behaelt das Recht ueber Neustarts hinweg. Die Dateien
 * gehoeren dem Nutzer und bleiben liegen, wenn die App deinstalliert wird.
 *
 * Fehler "ORDNER": Der Ordner ist weg oder das Recht wurde entzogen - er muss neu gewaehlt werden.
 */
object SicherungChannel {
    private const val CHANNEL = "de.feyzaras.onepiece_scanner/sicherung"
    private const val ANFRAGE_ORDNER = 4203
    private const val MIME = "application/json"
    private const val RECHTE = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    private val main = Handler(Looper.getMainLooper())

    /** Ein Auftrag nach dem anderen: Nie loescht das Aufraeumen, waehrend noch geschrieben wird. */
    private val arbeiter = Executors.newSingleThreadExecutor()

    private var activityRef: WeakReference<Activity>? = null
    private var auswahl: MethodChannel.Result? = null

    private class OrdnerFehlt(grund: String?) : Exception(grund)

    fun register(activity: Activity, messenger: BinaryMessenger) {
        activityRef = WeakReference(activity)
        val app = activity.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            fun text(name: String): String = call.argument<String>(name) ?: ""
            when (call.method) {
                "waehlen" -> waehlen(result)
                "loesen" -> imHintergrund(result) { loesen(app, Uri.parse(text("ordner"))) }
                "liste" -> imHintergrund(result) { liste(app, Uri.parse(text("ordner"))) }
                "schreiben" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || text("name").isEmpty()) {
                        result.error("ARG", "Name oder Inhalt fehlt", null)
                    } else {
                        imHintergrund(result) { schreiben(app, Uri.parse(text("ordner")), text("name"), bytes) }
                    }
                }
                "lesen" -> imHintergrund(result) { lesen(app, Uri.parse(text("datei"))) }
                "loeschen" -> imHintergrund(result) {
                    DocumentsContract.deleteDocument(app.contentResolver, Uri.parse(text("datei")))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun imHintergrund(result: MethodChannel.Result, arbeit: () -> Any?) {
        arbeiter.execute {
            try {
                val ergebnis = arbeit()
                main.post { result.success(if (ergebnis == Unit) null else ergebnis) }
            } catch (e: OrdnerFehlt) {
                main.post { result.error("ORDNER", e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("DATEI", e.message ?: e.javaClass.simpleName, null) }
            }
        }
    }

    // ------------------------------------------------------------------ Ordner waehlen

    private fun waehlen(result: MethodChannel.Result) {
        val activity = activityRef?.get()
        if (activity == null) {
            result.error("ARG", "Keine Oberfläche offen", null)
            return
        }
        // Eine offene Anfrage, deren Antwort nie kam, nicht haengen lassen
        auswahl?.success(null)
        auswahl = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            .addFlags(RECHTE or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        try {
            activity.startActivityForResult(intent, ANFRAGE_ORDNER)
        } catch (e: ActivityNotFoundException) {
            auswahl = null
            result.error("AUSWAHL", "Dieses Gerät bietet keine Ordnerauswahl an", null)
        }
    }

    /** Aus MainActivity.onActivityResult. true, wenn die Antwort hierher gehoert. */
    fun onErgebnis(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != ANFRAGE_ORDNER) return false
        val result = auswahl ?: return true
        auswahl = null
        val uri = data?.data
        val app = activityRef?.get()?.applicationContext
        if (resultCode != Activity.RESULT_OK || uri == null || app == null) {
            result.success(null)
            return true
        }
        imHintergrund(result) {
            app.contentResolver.takePersistableUriPermission(uri, RECHTE)
            mapOf("ordner" to uri.toString(), "name" to ordnerName(app, uri))
        }
        return true
    }

    private fun loesen(context: Context, ordner: Uri) {
        try {
            context.contentResolver.releasePersistableUriPermission(ordner, RECHTE)
        } catch (e: SecurityException) {
            // Das Recht war schon weg
        }
    }

    private fun dokument(ordner: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(ordner, DocumentsContract.getTreeDocumentId(ordner))

    /** "Documents/TCG" im Geraetespeicher, sonst der Name, den der Anbieter nennt. */
    private fun ordnerName(context: Context, ordner: Uri): String {
        if (ordner.authority == "com.android.externalstorage.documents") {
            val pfad = DocumentsContract.getTreeDocumentId(ordner).substringAfter(':')
            if (pfad.isNotEmpty()) return pfad
        }
        val name = context.contentResolver.query(dokument(ordner), arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        return name ?: "Gewählter Ordner"
    }

    /** Wirft [OrdnerFehlt], wenn in [ordner] nicht mehr geschrieben werden darf oder er weg ist. */
    private fun pruefen(resolver: ContentResolver, ordner: Uri) {
        if (resolver.persistedUriPermissions.none { it.uri == ordner && it.isWritePermission && it.isReadPermission }) {
            throw OrdnerFehlt("kein Zugriff mehr")
        }
        val da = try {
            resolver.query(dokument(ordner), arrayOf(Document.COLUMN_DOCUMENT_ID), null, null, null)
                ?.use { it.moveToFirst() } ?: false
        } catch (e: Exception) {
            // Geloeschter Ordner, ausgeworfene Karte: je nach Anbieter ein anderer Fehler
            throw OrdnerFehlt(e.message)
        }
        if (!da) throw OrdnerFehlt("Ordner nicht gefunden")
    }

    // ------------------------------------------------------------------ Dateien

    private fun liste(context: Context, ordner: Uri): List<Map<String, Any?>> {
        val resolver = context.contentResolver
        pruefen(resolver, ordner)
        val kinder = DocumentsContract.buildChildDocumentsUriUsingTree(ordner, DocumentsContract.getTreeDocumentId(ordner))
        val spalten = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_SIZE)
        val dateien = ArrayList<Map<String, Any?>>()
        resolver.query(kinder, spalten, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0) ?: continue
                dateien += mapOf(
                    "datei" to DocumentsContract.buildDocumentUriUsingTree(ordner, id).toString(),
                    "name" to (c.getString(1) ?: ""),
                    "groesse" to if (c.isNull(2)) null else c.getLong(2),
                )
            }
        }
        return dateien
    }

    /**
     * Legt immer eine neue Datei an und ueberschreibt nie eine vorhandene. Kommt sie nicht
     * vollstaendig an, wird sie wieder entfernt - eine halbe Sicherung ist schlimmer als keine.
     */
    private fun schreiben(context: Context, ordner: Uri, name: String, bytes: ByteArray): Map<String, String> {
        val resolver = context.contentResolver
        pruefen(resolver, ordner)
        val datei = DocumentsContract.createDocument(resolver, dokument(ordner), MIME, name)
            ?: throw IllegalStateException("Die Datei ließ sich nicht anlegen")
        try {
            val ausgabe = resolver.openOutputStream(datei, "w")
                ?: throw IllegalStateException("Die Datei ließ sich nicht öffnen")
            ausgabe.use { it.write(bytes) }
            // Cloud-Ordner nennen die Groesse mitunter erst nach dem Hochladen
            val groesse = groesse(resolver, datei)
            if (groesse != null && groesse > 0 && groesse != bytes.size.toLong()) {
                throw IllegalStateException("Die Datei kam unvollständig an")
            }
        } catch (e: Exception) {
            try {
                DocumentsContract.deleteDocument(resolver, datei)
            } catch (_: Exception) {
                // Dann bleibt sie liegen; beim Lesen faellt sie als unlesbar auf
            }
            throw e
        }
        return mapOf("datei" to datei.toString())
    }

    private fun groesse(resolver: ContentResolver, datei: Uri): Long? =
        resolver.query(datei, arrayOf(Document.COLUMN_SIZE), null, null, null)
            ?.use { if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null }

    private fun lesen(context: Context, datei: Uri): ByteArray {
        val eingabe = context.contentResolver.openInputStream(datei)
            ?: throw FileNotFoundException("Die Datei ließ sich nicht öffnen")
        return eingabe.use { it.readBytes() }
    }
}
