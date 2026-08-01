package com.example.prueba1

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yachay/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "availableRamMB" -> {
                        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val info = ActivityManager.MemoryInfo()
                        am.getMemoryInfo(info)
                        result.success((info.availMem / (1024 * 1024)).toInt())
                    }
                    "totalRamMB" -> {
                        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val info = ActivityManager.MemoryInfo()
                        am.getMemoryInfo(info)
                        result.success((info.totalMem / (1024 * 1024)).toInt())
                    }
                    "hasOpenCL" -> result.success(hasOpenCL())
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Detecta si el dispositivo expone una librería OpenCL del vendor
     * (rutas estándar en Android para Adreno, Mali y Pixel).
     */
    private fun hasOpenCL(): Boolean {
        val candidates = listOf(
            "/vendor/lib64/libOpenCL.so",
            "/vendor/lib/libOpenCL.so",
            "/system/lib64/libOpenCL.so",
            "/system/lib/libOpenCL.so",
            "/system/vendor/lib64/libOpenCL.so",
            "/system/vendor/lib/libOpenCL.so",
            "/vendor/lib64/libOpenCL-car.so",
            "/vendor/lib64/libOpenCL-pixel.so",
        )
        return candidates.any { File(it).exists() }
    }
}
