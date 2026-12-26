package app.tessera

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var bridge: Bridge? = null
    private var fresh = false

    override fun onCreate(savedInstanceState: Bundle?) {
        fresh = savedInstanceState == null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = Bridge(this, flutterEngine.dartExecutor.binaryMessenger).also {
            Bridge.ui = it
            if (fresh) it.arrived(intent)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.close()
        if (Bridge.ui === bridge) Bridge.ui = null
        bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bridge?.arrived(intent)
    }

    override fun onResume() {
        super.onResume()
        bridge?.resumed()
    }

    override fun onPause() {
        bridge?.paused()
        super.onPause()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (bridge?.answered(requestCode, resultCode, data) != true) super.onActivityResult(requestCode, resultCode, data)
    }
}
