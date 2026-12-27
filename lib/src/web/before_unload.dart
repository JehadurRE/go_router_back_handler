// Browser `beforeunload` guard, WASM-safe.
//
// On web this resolves to the `package:web` implementation
// (never `dart:html`); everywhere else it is a no-op stub, so
// `BackGuard` can call it unconditionally.
export 'before_unload_stub.dart'
    if (dart.library.js_interop) 'before_unload_web.dart';
