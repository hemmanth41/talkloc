package app.circles.talkloc

import android.content.Intent
import android.os.Build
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
                else -> result.notImplemented()
            }
        }
    }
}
