package com.theluciferee.novaplayer

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import io.flutter.plugin.common.MethodChannel

/**
 * Receives the Spotify sign-in redirect (novaplayer://spotify-auth?code=...)
 * from the browser, hands the URI to Dart and brings the existing NOVA task
 * back to the front.
 *
 * A separate, invisible activity on purpose: MainActivity is singleTop with an
 * empty taskAffinity and shares one cached Flutter engine, so letting the
 * browser start it directly could stack a second MainActivity on the same
 * engine. This one only forwards and finishes.
 */
class SpotifyAuthCallbackActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        forward(intent)
        finish()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        forward(intent)
        finish()
    }

    private fun forward(intent: Intent?) {
        val uri = intent?.data
        if (uri != null && uri.scheme == "novaplayer") {
            deliver(uri.toString())
        }
        // Same intent the launcher uses: resumes the existing task (and its
        // MainActivity) instead of creating a new one; starts the app if the
        // process was killed while the user was in the browser.
        packageManager.getLaunchIntentForPackage(packageName)?.let { launch ->
            launch.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
            )
            startActivity(launch)
        }
    }

    companion object {
        const val DEEP_LINK_CHANNEL = "com.theluciferee.novaplayer/deep_link"

        /** Link waiting for Dart (engine not running yet), read once. */
        @Volatile
        var pendingLink: String? = null

        fun deliver(link: String) {
            val engine = MainActivity.activeEngine
            if (engine != null) {
                MethodChannel(engine.dartExecutor.binaryMessenger, DEEP_LINK_CHANNEL)
                    .invokeMethod("onLink", link)
                // Also keep it until Dart confirms it was consumed via
                // takeInitialLink(): if the Dart listener is not attached yet
                // (engine up, provider not built) the call above is dropped.
                pendingLink = link
            } else {
                pendingLink = link
            }
        }
    }
}
