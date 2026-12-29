package com.example.asoud_erp

import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ir.asoud.asoud_erp/actions")
            .setMethodCallHandler { call, result ->
                if (call.method != "shareText") {
                    result.notImplemented()
                } else {
                    val text = call.argument<String>("text")
                    if (text.isNullOrBlank() || text.length > 20000) {
                        result.error("INVALID_TEXT", "اطلاعات اشتراک‌گذاری معتبر نیست.", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, text)
                            }
                            startActivity(Intent.createChooser(intent, "اشتراک اطلاعات تماس"))
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("UNAVAILABLE", "برنامه‌ای برای اشتراک‌گذاری در دسترس نیست.", null)
                        }
                    }
                }
            }
    }
}
