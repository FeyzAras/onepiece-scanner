package de.feyzaras.onepiece_scanner

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // Kanal fuer die Aktualisierung aus der App heraus
        InstallChannel.register(this, messenger)
        // Exporte im Download-Ordner ablegen
        DateiChannel.register(this, messenger)
        // Cardmarket-Angebote als Browser-Tab ueber der App
        LinkChannel.register(this, messenger)
        // Preisalarm: Hintergrundpruefung, Mitteilungen, Erlaubnis
        PreisAlarm.register(this, messenger)
        // Ordner fuer die automatische Sicherung
        SicherungChannel.register(this, messenger)
        // Per Mitteilung gestartet? Flutter fragt das Ziel nach dem Laden ab.
        PreisAlarm.merkeZiel(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        PreisAlarm.neuesZiel(intent)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!SicherungChannel.onErgebnis(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        PreisAlarm.onErlaubnis(requestCode, grantResults)
    }
}
