package com.waxx.waxx_launcher

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val prefs = getSharedPreferences("waxx", Context.MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "waxx/launcher").setMethodCallHandler { call, result ->
            when (call.method) {
                "apps" -> Thread {
                    val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                    val apps = packageManager.queryIntentActivities(intent, 0)
                        .filter { it.activityInfo.packageName != packageName }
                        .distinctBy { it.activityInfo.packageName }
                        .map {
                            mapOf(
                                "name" to it.loadLabel(packageManager).toString(),
                                "id" to it.activityInfo.packageName,
                                "icon" to png(it.loadIcon(packageManager))
                            )
                        }
                    runOnUiThread { result.success(apps) }
                }.start()
                "open" -> {
                    packageManager.getLaunchIntentForPackage(call.arguments as String)?.let { startActivity(it) }
                    result.success(null)
                }
                "prefs" -> result.success(prefs.all)
                "save" -> {
                    prefs.edit().putString(call.argument<String>("key"), call.argument<String>("value")).apply()
                    result.success(null)
                }
                "defaultHome" -> {
                    startActivity(Intent(Settings.ACTION_HOME_SETTINGS))
                    result.success(null)
                }
                "notifications" -> {
                    try {
                        Class.forName("android.app.StatusBarManager")
                            .getMethod("expandNotificationsPanel")
                            .invoke(getSystemService("statusbar"))
                    } catch (e: Exception) {
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun png(d: Drawable): ByteArray {
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, 96, 96)
        d.draw(Canvas(bitmap))
        return ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }
}
