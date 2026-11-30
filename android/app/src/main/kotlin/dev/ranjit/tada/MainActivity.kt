package dev.ranjit.tada

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // In-app updates from GitHub releases (lib/update/).
        UpdateInstaller.register(flutterEngine, this)
    }
}
