import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Attaches a `beforeunload` listener that asks the browser to
/// show its leave-page confirmation, and returns the listener as
/// the handle for [removeBeforeUnloadListener].
///
/// Browsers only show the prompt after the user has interacted
/// with the page, and the message text is the browser's own —
/// custom strings are ignored by modern browsers.
Object? addBeforeUnloadListener() {
  final web.EventListener listener = (web.Event event) {
    event.preventDefault();
    // Legacy signal some browsers still require alongside
    // preventDefault(); the value itself is never displayed.
    (event as web.BeforeUnloadEvent).returnValue = '';
  }.toJS;
  web.window.addEventListener('beforeunload', listener);
  return listener;
}

/// Detaches a listener attached by [addBeforeUnloadListener].
/// Passing the exact handle matters: a fresh closure would not
/// match and the listener would leak.
void removeBeforeUnloadListener(Object? handle) {
  if (handle == null) return;
  web.window.removeEventListener(
    'beforeunload',
    handle as web.EventListener,
  );
}
