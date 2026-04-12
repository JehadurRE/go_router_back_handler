# go_router_back_handler Example

This example demonstrates how to use the `go_router_back_handler` package in a Flutter application.

## Features Demonstrated

1. **Root Route Exit Confirmation** - Try pressing back on Login or Home screens
2. **Sequential Flow Navigation** - Registration steps (Step 1 → Step 2 → Step 3)
3. **Parent-Child Navigation** - Profile/Settings → Home, Details → List
4. **Module Navigation** - List → Home → Root
5. **Debug Logging** - See detailed logs in console

## Running the Example

1. Ensure you have Flutter installed
2. Navigate to the example directory:
   ```bash
   cd example
   ```
3. Get dependencies:
   ```bash
   flutter pub get
   ```
4. Run the app:
   ```bash
   flutter run
   ```

## Testing Back Button Behavior

### Root Routes (Exit Confirmation)
- Go to **Login** or **Home** screen
- Press back once → See green toast "Press back again to exit"
- Press back again within 2 seconds → See exit dialog
- Wait 3 seconds and press back → Toast appears again (timer reset)

### Sequential Flow (Registration)
- Go to **Register Step 1**
- Navigate to **Step 2** → Press back → Goes to Step 1
- Navigate to **Step 3** → Press back → Goes to Step 2

### Parent-Child Navigation
- Go to **Profile** → Press back → Goes to Home
- Go to **Settings** → Press back → Goes to Home
- Go to **List** → **Details** → Press back → Goes to List

### Module Navigation
- Go to **List** → Press back → Goes to Home
- From **Home** → Press back → Shows exit confirmation

## MainActivity Configuration

Don't forget to update your `MainActivity.kt`:

```kotlin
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
                override fun success(result: Any?) {}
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
```

## Debug Mode

The example has debug mode enabled. Check your console to see detailed logs:

```
✅ GoRouterBackHandler initialized
   Root routes: [/, /login, /home]
   Route hierarchy: 8 routes
🔙 BACK BUTTON PRESSED
   📍 Current: /profile
   ⬆️  Parent found: /home
   ➡️  Navigating to parent
```

## Learn More

- [Package Documentation](https://pub.dev/packages/go_router_back_handler)
- [API Reference](https://pub.dev/documentation/go_router_back_handler/latest/)
- [GitHub Repository](https://github.com/yourusername/go_router_back_handler)
