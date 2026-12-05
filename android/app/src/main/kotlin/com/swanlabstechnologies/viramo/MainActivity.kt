package com.swanlabstechnologies.viramo

import android.content.pm.PackageManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Screens showing identity documents (Aadhaar, PAN) ask for
        // FLAG_SECURE: no screenshots, no screen recording, and a blank
        // preview in the recent-apps list. See lib/core/platform/secure_screen.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURE_SCREEN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enable" -> {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(null)
                    }
                    "disable" -> {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MAPS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isConfigured" -> result.success(mapsKeyConfigured())
                    else -> result.notImplemented()
                }
            }
    }

    /** Whether a Google Maps key was injected; the map is shown only then. */
    private fun mapsKeyConfigured(): Boolean =
        try {
            val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            !info.metaData?.getString(MAPS_KEY_NAME).isNullOrBlank()
        } catch (error: PackageManager.NameNotFoundException) {
            false
        }

    private companion object {
        const val SECURE_SCREEN_CHANNEL = "app/secure_screen"
        const val MAPS_CHANNEL = "app/maps"
        const val MAPS_KEY_NAME = "com.google.android.geo.API_KEY"
    }
}
