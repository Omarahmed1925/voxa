package com.omar.voxa

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // Spec 012 AC26: before Android 12 there is no system splash over Flutter.
    private var launchScreenGone = Build.VERSION.SDK_INT < Build.VERSION_CODES.S
    private val waiting = mutableListOf<MethodChannel.Result>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Flutter's first frame is the same dot in the same place, so the
            // system splash goes at once, without its default exit animation
            // (a fade while the app slides up: the dot blinked and jumped).
            // Then the splash animation may start: until now it was hidden.
            splashScreen.setOnExitAnimationListener { view ->
                view.remove()
                onLaunchScreenGone()
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "voxa/launch_screen")
            .setMethodCallHandler { call, result ->
                when {
                    call.method != "gone" -> result.notImplemented()
                    launchScreenGone -> result.success(null)
                    else -> waiting.add(result)
                }
            }
    }

    private fun onLaunchScreenGone() {
        launchScreenGone = true
        waiting.forEach { it.success(null) }
        waiting.clear()
    }
}
