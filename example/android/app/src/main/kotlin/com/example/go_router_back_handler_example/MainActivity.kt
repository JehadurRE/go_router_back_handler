package com.example.go_router_back_handler_example

import io.flutter.embedding.android.FlutterActivity
import android.os.Bundle
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
    }
    
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
            val channel = MethodChannel(messenger, "com.gorouter.back_handler/back_button")
            channel.invokeMethod("onBackPressed", null, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    // Flutter handled it
                }
                
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    this@MainActivity.finish()
                }
                
                override fun notImplemented() {
                    this@MainActivity.finish()
                }
            })
        }
    }
}
