import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Attempts to deliver [text] to an injected Android WebView JS interface
/// (`window.GasGroupAndroid`, `window.GasGroupBridge`, or `window.AndroidShare`),
/// calling `shareText(text)` or `share(text)`.
bool tryShareViaWebBridge(String text) {
  const bridgeNames = <String>[
    'GasGroupAndroid',
    'GasGroupBridge',
    'AndroidShare',
  ];
  const methodNames = <String>['shareText', 'share'];

  for (final bridgeName in bridgeNames) {
    final bridgeAny = globalContext[bridgeName];
    if (bridgeAny == null || !bridgeAny.isA<JSObject>()) {
      continue;
    }
    final bridge = bridgeAny as JSObject;
    for (final methodName in methodNames) {
      if (!bridge.has(methodName)) continue;
      final fn = bridge[methodName];
      if (fn == null || !fn.isA<JSFunction>()) continue;
      try {
        bridge.callMethod<JSAny?>(methodName.toJS, text.toJS);
        return true;
      } on Object {
        // Fall back to SharePlus if the host bridge throws.
      }
    }
  }
  return false;
}
