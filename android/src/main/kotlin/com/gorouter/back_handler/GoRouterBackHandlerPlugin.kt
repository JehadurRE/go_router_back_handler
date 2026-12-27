package com.gorouter.back_handler

import android.app.Activity
import android.os.Build
import android.view.KeyEvent
import android.view.Window
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel

/**
 * Zero-config back interception for go_router_back_handler.
 *
 * Dart arms interception with `setEnabled(true)` from
 * `GoRouterBackHandler.initialize` (and disarms on dispose), so an
 * app that never initializes keeps the platform default behaviour.
 *
 * Both hooks are installed together, because neither covers
 * every device on its own:
 *
 * - API 33+: registers an [OnBackInvokedCallback] at
 *   [OnBackInvokedDispatcher.PRIORITY_OVERLAY], which is what
 *   predictive back dispatches to. The higher priority matters:
 *   FlutterActivity registers its own callback at PRIORITY_DEFAULT
 *   (later, e.g. when a route is pushed), and at equal priority
 *   Android delivers to the most recently registered callback, so
 *   a default-priority plugin callback would be bypassed on
 *   pushed routes. The deprecated `Activity.onBackPressed` stops
 *   being called on Android 16 / targetSdk 36, so this callback
 *   is the future-proof hook. A Dart `notHandled` reply delegates
 *   to `Activity.onBackPressed()`, i.e. back to Flutter.
 * - Every API level: wraps the activity window callback and
 *   consumes KEYCODE_BACK. On API 33+ this is the fallback for
 *   when predictive back is off (the default on Android 13-15 and
 *   for targetSdk <= 35), where the system ignores the
 *   OnBackInvokedCallback and the hardware key is all that
 *   arrives. It also makes any leftover manual `onBackPressed`
 *   override in MainActivity unreachable (the install codemod
 *   removes it).
 *
 * When predictive back is on, one hardware press can in
 * principle surface through both hooks; a short dedup guard in
 * [dispatchToDart] makes sure it is only decided once.
 *
 * Dart replies true when it consumed the press. A false reply, an
 * error, or notImplemented falls back to the activity default, so
 * a press is never silently swallowed.
 */
class GoRouterBackHandlerPlugin : FlutterPlugin, ActivityAware {
    private lateinit var channel: MethodChannel
    private var activity: Activity? = null
    private var enabled: Boolean = false

    private var backCallback: OnBackInvokedCallback? = null
    private var originalWindowCallback: Window.Callback? = null
    private var windowCallbackInstalled: Boolean = false

    // Dedup guard: timestamp (uptime) of the last press handed to
    // Dart, whichever hook delivered it.
    private var lastDispatchUptimeMs: Long = 0L

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(
            binding.binaryMessenger,
            "com.gorouter.back_handler/back_button"
        )
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setEnabled" -> {
                    enabled = call.arguments as? Boolean ?: false
                    applyInterception()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        enabled = false
        applyInterception()
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        applyInterception()
    }

    override fun onDetachedFromActivityForConfigChanges() {
        removeInterception()
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(
        binding: ActivityPluginBinding
    ) {
        activity = binding.activity
        applyInterception()
    }

    override fun onDetachedFromActivity() {
        removeInterception()
        activity = null
    }

    private fun applyInterception() {
        if (enabled) installInterception() else removeInterception()
    }

    private fun installInterception() {
        val current = activity ?: return
        // Predictive-back callback (API 33+). PRIORITY_OVERLAY, not
        // PRIORITY_DEFAULT: FlutterActivity registers its own
        // callback at the default priority after us, and Android
        // delivers to the newest callback at equal priority.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            backCallback == null
        ) {
            val callback = OnBackInvokedCallback { dispatchToDart() }
            backCallback = callback
            current.onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_OVERLAY,
                callback
            )
        }
        // KEYCODE_BACK fallback on every API level: the only hook
        // below API 33, and on API 33+ the hook that still fires
        // when predictive back is off and the callback above is
        // ignored by the system.
        if (!windowCallbackInstalled) {
            val window = current.window ?: return
            val original = window.callback
            originalWindowCallback = original
            window.callback = BackKeyWindowCallback(original) {
                dispatchToDart()
            }
            windowCallbackInstalled = true
        }
    }

    private fun removeInterception() {
        val current = activity
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val callback = backCallback
            if (callback != null && current != null) {
                current.onBackInvokedDispatcher
                    .unregisterOnBackInvokedCallback(callback)
            }
            backCallback = null
        }
        if (windowCallbackInstalled) {
            val window = current?.window
            val original = originalWindowCallback
            // Only restore if nobody else wrapped after us.
            if (window != null && window.callback is BackKeyWindowCallback) {
                window.callback = original
            }
            originalWindowCallback = null
            windowCallbackInstalled = false
        }
    }

    private fun dispatchToDart() {
        // One physical press, one decision: with predictive back
        // on, a hardware press can surface through both the
        // OnBackInvokedCallback and the KEYCODE_BACK window
        // wrapper. The duplicate arrives effectively at the same
        // instant, so only a very short window is suppressed; a
        // deliberate second press (double-back-to-exit) is far
        // slower than this and always goes through.
        val now = android.os.SystemClock.uptimeMillis()
        if (now - lastDispatchUptimeMs < DEDUP_WINDOW_MS) return
        lastDispatchUptimeMs = now
        channel.invokeMethod("onBackPressed", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (result != true) fallback()
            }

            override fun error(
                errorCode: String,
                errorMessage: String?,
                errorDetails: Any?
            ) {
                fallback()
            }

            override fun notImplemented() {
                fallback()
            }
        })
    }

    @Suppress("DEPRECATION")
    private fun fallback() {
        val current = activity ?: return
        // Direct call: does not re-enter key dispatch or the
        // predictive-back callback, so it cannot loop. For a plain
        // FlutterActivity this forwards to the engine's popRoute;
        // when nothing can pop the activity finishes, which is the
        // platform default the press would have had anyway.
        current.onBackPressed()
    }

    private companion object {
        /** Same-press duplicate suppression window; see dispatch. */
        const val DEDUP_WINDOW_MS = 120L
    }

    /**
     * Window callback that consumes the hardware back key and
     * forwards everything else untouched.
     */
    private class BackKeyWindowCallback(
        private val delegate: Window.Callback?,
        private val onBack: () -> Unit
    ) : Window.Callback by (delegate ?: EmptyWindowCallback) {
        override fun dispatchKeyEvent(event: KeyEvent): Boolean {
            if (event.keyCode == KeyEvent.KEYCODE_BACK) {
                if (event.action == KeyEvent.ACTION_UP &&
                    !event.isCanceled
                ) {
                    onBack()
                }
                // Consume down and up so the activity (and any
                // legacy onBackPressed override) never sees it.
                return true
            }
            return delegate?.dispatchKeyEvent(event) ?: false
        }
    }

    private object EmptyWindowCallback : Window.Callback {
        override fun dispatchKeyEvent(event: KeyEvent) = false
        override fun dispatchKeyShortcutEvent(event: KeyEvent) = false
        override fun dispatchTouchEvent(
            event: android.view.MotionEvent
        ) = false

        override fun dispatchTrackballEvent(
            event: android.view.MotionEvent
        ) = false

        override fun dispatchGenericMotionEvent(
            event: android.view.MotionEvent
        ) = false

        override fun dispatchPopulateAccessibilityEvent(
            event: android.view.accessibility.AccessibilityEvent
        ) = false

        override fun onCreatePanelView(featureId: Int): android.view.View? =
            null

        override fun onCreatePanelMenu(
            featureId: Int,
            menu: android.view.Menu
        ) = false

        override fun onPreparePanel(
            featureId: Int,
            view: android.view.View?,
            menu: android.view.Menu
        ) = false

        override fun onMenuOpened(featureId: Int, menu: android.view.Menu) =
            false

        override fun onMenuItemSelected(
            featureId: Int,
            item: android.view.MenuItem
        ) = false

        override fun onWindowAttributesChanged(
            attrs: android.view.WindowManager.LayoutParams
        ) {
        }

        override fun onContentChanged() {}
        override fun onWindowFocusChanged(hasFocus: Boolean) {}
        override fun onAttachedToWindow() {}
        override fun onDetachedFromWindow() {}
        override fun onPanelClosed(featureId: Int, menu: android.view.Menu) {}
        override fun onSearchRequested() = false
        override fun onSearchRequested(
            searchEvent: android.view.SearchEvent
        ) = false

        override fun onWindowStartingActionMode(
            callback: android.view.ActionMode.Callback
        ): android.view.ActionMode? = null

        override fun onWindowStartingActionMode(
            callback: android.view.ActionMode.Callback,
            type: Int
        ): android.view.ActionMode? = null

        override fun onActionModeStarted(mode: android.view.ActionMode) {}
        override fun onActionModeFinished(mode: android.view.ActionMode) {}
    }
}
