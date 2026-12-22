package at.dartvision.dartvision_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var speech: Speech? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val output = Speech(applicationContext)
        speech = output
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "at.dartvision/speech")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> output.speak(call.arguments as String) { ok -> result.success(ok) }
                    "stop" -> {
                        output.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        speech?.shutdown()
        speech = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
