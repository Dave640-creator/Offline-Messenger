package com.offlinemessenger.app

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges Dart calls to the native foreground service (see
 * [BluetoothForegroundService]). Flutter has no built-in API for
 * starting a true foreground service, so this thin MethodChannel is the
 * standard way to reach into platform code for that one piece of
 * functionality while everything else stays in Dart.
 *
 * Channel contract (must match `ForegroundServiceController` in Dart):
 *   - method "start", arguments {"peerName": String} -> starts the
 *     foreground service with a "Connected to <peerName>" notification.
 *   - method "stop" -> stops the foreground service.
 */
class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.offlinemessenger.app/foreground_service"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val peerName = call.argument<String>("peerName") ?: "a nearby device"
                        val intent = Intent(this, BluetoothForegroundService::class.java).apply {
                            action = BluetoothForegroundService.ACTION_START
                            putExtra(BluetoothForegroundService.EXTRA_PEER_NAME, peerName)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(null)
                    }
                    "stop" -> {
                        val intent = Intent(this, BluetoothForegroundService::class.java).apply {
                            action = BluetoothForegroundService.ACTION_STOP
                        }
                        startService(intent)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
