package de.feyzaras.onepiece_scanner

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsClient
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Oeffnet eine Webseite als Browser-Tab ueber der App (Custom Tab) - fuer die Angebote
 * einer Karte auf Cardmarket.
 *
 * Bewusst ein Tab im Browser und keine WebView in der App: Der Browser hat den
 * Cardmarket-Login und die Cookie-Zustimmung des Nutzers, und die Cloudflare-Pruefung der
 * Seite laeuft dort ohne Umweg. "Zurueck" schliesst den Tab und fuehrt in die App.
 */
object LinkChannel {
    private const val CHANNEL = "de.feyzaras.onepiece_scanner/links"

    /** Farbe der Leiste - kSurface der App. */
    private const val LEISTE = 0xFF15181D.toInt()

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "oeffnen" -> result.success(oeffnen(activity, call.argument<String>("url")))
                else -> result.notImplemented()
            }
        }
    }

    /** true, wenn ein Browser die Seite zeigt. Nur https - andere Adressen oeffnet der Kanal nicht. */
    private fun oeffnen(activity: Activity, url: String?): Boolean {
        val uri = url?.let(Uri::parse) ?: return false
        if (uri.scheme != "https" || uri.host.isNullOrEmpty()) return false

        val tab = CustomTabsIntent.Builder()
            .setShowTitle(true)
            .setColorScheme(CustomTabsIntent.COLOR_SCHEME_DARK)
            .setDefaultColorSchemeParams(CustomTabColorSchemeParams.Builder().setToolbarColor(LEISTE).build())
            .build()
        // Gezielt der Browser: Faengt eine andere App cardmarket.com-Links ab, kennt sie den
        // Filter in der Adresse womoeglich nicht. Kein Browser mit Custom Tabs: das System waehlt.
        // Den Browser findet getPackageName ab Android 11 nur dank <queries> im Manifest.
        CustomTabsClient.getPackageName(activity, emptyList())?.let { tab.intent.setPackage(it) }
        return try {
            tab.launchUrl(activity, uri)
            true
        } catch (e: ActivityNotFoundException) {
            try {
                activity.startActivity(Intent(Intent.ACTION_VIEW, uri))
                true
            } catch (e: ActivityNotFoundException) {
                false
            }
        }
    }
}
