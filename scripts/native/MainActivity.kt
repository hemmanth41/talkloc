package app.circles.talkloc

import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pintalk/native")

        MicService.onToggle = {
            runOnUiThread { channel.invokeMethod("toggleTalk", null) }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startMic" -> {
                    try {
                        val intent = Intent(this, MicService::class.java)
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent)
                        else startService(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("mic", e.toString(), null)
                    }
                }
                "stopMic" -> {
                    try {
                        MicService.talking = false
                        startService(Intent(this, MicService::class.java).setAction(MicService.ACTION_STOP))
                    } catch (e: Exception) {
                    }
                    result.success(true)
                }
                "talking" -> {
                    try {
                        val on = call.arguments as? Boolean ?: false
                        startService(
                            Intent(this, MicService::class.java)
                                .setAction(MicService.ACTION_TALKING)
                                .putExtra("on", on)
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("mic", e.toString(), null)
                    }
                }
                "manufacturer" -> result.success(Build.MANUFACTURER ?: "")
                "canFullScreen" -> {
                    if (Build.VERSION.SDK_INT >= 34) {
                        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                        result.success(nm.canUseFullScreenIntent())
                    } else {
                        result.success(true)
                    }
                }
                "openFullScreenSettings" -> {
                    try {
                        val intent = if (Build.VERSION.SDK_INT >= 34) {
                            Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:" + packageName)
                            )
                        } else {
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:" + packageName)
                            )
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("settings", e.toString(), null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
