package app.plury.live

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // For the feedback form. Dart itself only knows the build's name, which can hold the phone's model.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.plury.live/system").setMethodCallHandler { call, result ->
            if (call.method == "androidVersion") result.success(Build.VERSION.RELEASE) else result.notImplemented()
        }
    }
}
