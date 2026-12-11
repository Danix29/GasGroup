import 'web_share_bridge_stub.dart'
    if (dart.library.js_interop) 'web_share_bridge_web.dart' as impl;

/// Attempts to deliver [text] to a host Android WebView JavaScript bridge
/// (such as `GasGroupAndroid.shareText`, `GasGroupBridge.shareText`, or
/// `AndroidShare.shareText`), returning `true` when handled natively.
bool tryShareViaWebBridge(String text) => impl.tryShareViaWebBridge(text);
