package com.waytoairport

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class MainActivity : FlutterActivity() {
    private val mainScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var surfaceChannel: MethodChannel? = null
    private var navigationChannel: MethodChannel? = null
    private var pendingRoute: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        captureRouteFromIntent(intent, dispatchImmediately = false)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureRouteFromIntent(intent, dispatchImmediately = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        )
        val navChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NAVIGATION_CHANNEL_NAME,
        )
        surfaceChannel = channel
        navigationChannel = navChannel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "syncSurfaces" -> {
                    mainScope.launch(Dispatchers.Default) {
                        SurfaceSyncCoordinator.syncAll(applicationContext)
                        launch(Dispatchers.Main) {
                            result.success(null)
                        }
                    }
                }

                "consumeInitialRoute" -> {
                    val route = pendingRoute
                    pendingRoute = null
                    result.success(route)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        surfaceChannel?.setMethodCallHandler(null)
        surfaceChannel = null
        navigationChannel = null
        mainScope.cancel()
        super.onDestroy()
    }

    private fun captureRouteFromIntent(intent: Intent?, dispatchImmediately: Boolean) {
        val route = DeepLinkIntents.extractRoute(intent) ?: return
        val navChannel = navigationChannel
        if (dispatchImmediately && navChannel != null) {
            navChannel.invokeMethod("onNavigateRoute", route)
        } else {
            pendingRoute = route
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.waytoairport/native_surfaces"
        private const val NAVIGATION_CHANNEL_NAME = "com.waytoairport/native_navigation"
    }
}
