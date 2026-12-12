import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Clears any registered Service Workers and CacheStorage entries, then reloads
/// the page with a fresh cache-busting query parameter so Android WebView and
/// iOS Safari always load the newest deployed bundle.
Future<bool> performWebCacheBustReload() async {
  try {
    final navigatorObj = globalContext['navigator'];
    if (navigatorObj != null && navigatorObj.isA<JSObject>()) {
      final nav = navigatorObj as JSObject;
      final swAny = nav['serviceWorker'];
      if (swAny != null && swAny.isA<JSObject>()) {
        final sw = swAny as JSObject;
        if (sw.has('getRegistrations')) {
          final promise = sw.callMethod<JSPromise<JSArray<JSAny?>>>(
            'getRegistrations'.toJS,
          );
          final regs = (await promise.toDart).toDart;
          for (final regAny in regs) {
            if (regAny != null && regAny.isA<JSObject>()) {
              final reg = regAny as JSObject;
              if (reg.has('unregister')) {
                await reg
                    .callMethod<JSPromise<JSAny?>>('unregister'.toJS)
                    .toDart;
              }
            }
          }
        }
      }
    }
  } on Object {
    // Ignore if ServiceWorker API is unavailable.
  }

  try {
    final cachesAny = globalContext['caches'];
    if (cachesAny != null && cachesAny.isA<JSObject>()) {
      final caches = cachesAny as JSObject;
      if (caches.has('keys') && caches.has('delete')) {
        final keys = (await caches
                .callMethod<JSPromise<JSArray<JSString>>>('keys'.toJS)
                .toDart)
            .toDart;
        for (final key in keys) {
          await caches
              .callMethod<JSPromise<JSAny?>>('delete'.toJS, key)
              .toDart;
        }
      }
    }
  } on Object {
    // Ignore if CacheStorage API is unavailable.
  }

  try {
    final locAny = globalContext['location'];
    if (locAny != null && locAny.isA<JSObject>()) {
      final loc = locAny as JSObject;
      final href = (loc['href'] as JSString?)?.toDart;
      if (href != null && href.isNotEmpty) {
        final currentUri = Uri.parse(href);
        final nextParams = Map<String, String>.from(currentUri.queryParameters)
          ..['v'] = DateTime.now().millisecondsSinceEpoch.toString();
        final nextUri = currentUri.replace(queryParameters: nextParams);
        loc.callMethod<JSAny?>('replace'.toJS, nextUri.toString().toJS);
        return true;
      }
    }
  } on Object {
    // Fallback below.
  }
  return false;
}
