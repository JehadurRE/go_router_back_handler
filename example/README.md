# go_router_back_handler Example

This example demonstrates how to use the `go_router_back_handler` package in a Flutter application.

## Features Demonstrated

1. **Root Route Exit Confirmation** - Try pressing back on Login or Home screens
2. **Sequential Flow Navigation** - Registration steps (Step 1 → Step 2 → Step 3)
3. **Parent-Child Navigation** - Profile/Settings → Home, Details → List
4. **Module Navigation** - List → Home → Root
5. **Shell Tabs** - StatefulShellRoute branches with
   `ShellBackPolicy.backToHomeBranch()` and a guarded form tab
6. **Web** - the same example builds for web (`flutter build web
   --wasm`); a dirty form warns before the tab closes/reloads
7. **Debug Logging** - See detailed logs in console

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

### Shell Tabs (Home → Shell tabs demo)
- Home tab → **Open detail (push)** → Press back → branch stack pops
- Search/Form tab root → Press back → switches to the Home tab
- Home tab root → Press back → exit policy
- Type in the Form tab → Press back → discard confirmation; on
  web, closing/reloading the tab also warns while dirty

## MainActivity Configuration

None. Since 1.1.0 the plugin intercepts back presses itself
(predictive-back callback on API 33+, key-event fallback when
predictive back is off and below API 33), so `MainActivity.kt`
stays the stock Flutter one:

```kotlin
package com.example.go_router_back_handler_example

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
```

The example manifest sets `android:enableOnBackInvokedCallback="true"`
so the predictive-back animation is enabled; interception works
either way.

## Debug Mode

The example has debug mode enabled. Check your console to see detailed logs:

```
GoRouterBackHandler: initialized (rootRoutes: [/, /login, /home], ...)
GoRouterBackHandler: back pressed at /profile
GoRouterBackHandler: decision: navigatedToParent
```

## Learn More

- [Package Documentation](https://pub.dev/packages/go_router_back_handler)
- [API Reference](https://pub.dev/documentation/go_router_back_handler/latest/)
- [GitHub Repository](https://github.com/JehadurRE/go_router_back_handler)
