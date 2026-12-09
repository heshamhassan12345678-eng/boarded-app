package com.boardedapp.boarded

import android.Manifest
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit

/**
 * PDF mode shows every PDF on the device, which Android only allows with
 * "All files access" (Android 11+) or the storage permission (older versions).
 */
class MainActivity : FlutterActivity() {
    private val prefs get() = getSharedPreferences("boarded", Context.MODE_PRIVATE)

    /** Whether this run asked for the older graphics engine (Skia). */
    private var safeGraphicsNow = false

    /**
     * "Safe graphics" (Crash report in the actions menu): the older, simpler
     * graphics engine, for boards whose graphics chip freezes with the new one.
     */
    override fun getFlutterEngineFlags(): List<String> {
        val flags = super.getFlutterEngineFlags().toMutableList()
        safeGraphicsNow = prefs.getBoolean("safeGraphics", false)
        if (safeGraphicsNow) flags.add("--enable-impeller=false")
        return flags
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "boarded/health")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "device" -> result.success(device())
                    "getSafeGraphics" -> result.success(prefs.getBoolean("safeGraphics", false))
                    "setSafeGraphics" -> {
                        prefs.edit().putBoolean("safeGraphics", call.arguments == true).commit()
                        result.success(null)
                    }
                    // Reading files and the system log can take a moment: not on
                    // the thread that draws the screen.
                    "exits" -> inBackground(result) { exits() }
                    "systemLog" -> inBackground(result) { systemLog() }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "boarded/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasAllFiles" -> result.success(hasAllFiles())
                    "askAllFiles" -> {
                        askAllFiles()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasAllFiles(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }

    private fun askAllFiles() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                        Uri.parse("package:$packageName"),
                    ),
                )
            } catch (e: Exception) {
                startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
            }
        } else {
            requestPermissions(arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE), 7)
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val value = try { work() } catch (e: Throwable) { null }
            runOnUiThread { result.success(value) }
        }.start()
    }

    private fun device(): Map<String, Any?> {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        return mapOf(
            "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "android" to "${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})",
            "chip" to listOfNotNull(
                Build.HARDWARE,
                Build.BOARD,
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Build.SOC_MODEL else null,
            ).joinToString(" / "),
            "memory" to "${mem.totalMem / (1 shl 20)} MB (app limit ${am.memoryClass} MB" +
                "${if (am.isLowRamDevice) ", low-memory device" else ""})",
            "opengl es" to am.deviceConfigurationInfo.glEsVersion,
            "vulkan" to packageManager.hasSystemFeature(PackageManager.FEATURE_VULKAN_HARDWARE_VERSION),
            "safe graphics" to safeGraphicsNow,
        )
    }

    /** How the last runs ended, newest first (Android 11 and newer). */
    private fun exits(): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return am.getHistoricalProcessExitReasons(packageName, 0, 6).map { e ->
            mapOf(
                "pid" to e.pid,
                "time" to e.timestamp,
                "reason" to reasonName(e.reason),
                "description" to (e.description ?: ""),
                // An ANR comes with what every thread was doing (text); a native
                // crash's record is binary, so it is left out.
                "trace" to if (e.reason == ApplicationExitInfo.REASON_ANR) {
                    e.traceInputStream?.use { input ->
                        String(input.readNBytesCompat(64 * 1024))
                    } ?: ""
                } else {
                    ""
                },
            )
        }
    }

    private fun java.io.InputStream.readNBytesCompat(max: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(8192)
        while (out.size() < max) {
            val n = read(buf, 0, minOf(buf.size, max - out.size()))
            if (n < 0) break
            out.write(buf, 0, n)
        }
        return out.toByteArray()
    }

    private fun reasonName(reason: Int): String = when (reason) {
        ApplicationExitInfo.REASON_ANR -> "ANR"
        ApplicationExitInfo.REASON_CRASH -> "CRASH"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "DEPENDENCY_DIED"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE_USAGE"
        ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INITIALIZATION_FAILURE"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
        ApplicationExitInfo.REASON_OTHER -> "OTHER"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "PERMISSION_CHANGE"
        ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "USER_REQUESTED"
        else -> "UNKNOWN($reason)"
    }

    /** The system log lines this app may read (its own), newest last. */
    private fun systemLog(): String {
        val p = ProcessBuilder("logcat", "-d", "-t", "600", "-v", "time")
            .redirectErrorStream(true)
            .start()
        val text = p.inputStream.bufferedReader().use { it.readText() }
        p.waitFor(5, TimeUnit.SECONDS)
        p.destroy()
        return text
    }
}
