import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Use the page's queue, including its SDK-provided push implementation when
/// the SDK has already loaded. Never replace an existing queue or load a tag.
void whenDidomiReady(void Function(DidomiJs) callback) {
  final page = _Page(web.window);
  final queue = page.didomiOnReady ??= _ReadyQueue(JSArray<JSFunction>());
  queue.push(callback.toJS);
}

extension type _Page(JSObject _) implements JSObject {
  external _ReadyQueue? get didomiOnReady;
  external set didomiOnReady(_ReadyQueue? value);
}

extension type _ReadyQueue(JSObject _) implements JSObject {
  external void push(JSFunction callback);
}

/// Subset of the public Didomi Web SDK API used by the Flutter plugin.
extension type DidomiJs(JSObject _) implements JSObject {
  external void on(String event, JSFunction callback);
  external void off(String event, JSFunction callback);
  @JS('addVendorStatusListener')
  external JSAny? get _addVendor;
  @JS('removeVendorStatusListener')
  external JSAny? get _removeVendor;
  bool get supportsVendorListeners => _addVendor.isA<JSFunction>() && _removeVendor.isA<JSFunction>();
  external int addVendorStatusListener(String id, JSFunction callback);
  external void removeVendorStatusListener(String id, int index);
  external NoticeJs get notice;
  external PreferencesJs get preferences;
  external bool shouldUserStatusBeCollected();
  external bool isUserStatusPartial();
  external JSObject getCurrentUserStatus();
  external bool setCurrentUserStatus(JSObject status);
  external TransactionJs openCurrentUserStatusTransaction();
  external JSArray<JSString> getRequiredPurposeIds();
  external JSArray<JSObject> getRequiredVendors([String namespace]);
  external void reset();

  /// Some SDK versions clear the choices without redisplaying the notice.
  /// Leave the SDK in control if we cannot check both UI layers.
  void redisplayNoticeIfNeeded() {
    if (notice.canShow &&
        preferences.canCheckVisibility &&
        shouldUserStatusBeCollected() &&
        !notice.isVisible() &&
        !preferences.isVisible()) {
      notice.show();
    }
  }
}

extension type NoticeJs(JSObject _) implements JSObject {
  external bool isVisible();
  @JS('show')
  external JSAny? get _show;
  bool get canShow => _show.isA<JSFunction>();
  external void show();
}

extension type PreferencesJs(JSObject _) implements JSObject {
  external void show(String view);
  @JS('isVisible')
  external JSAny? get _isVisible;
  bool get canCheckVisibility => _isVisible.isA<JSFunction>();
  external bool isVisible();
}

extension type TransactionJs(JSObject _) implements JSObject {
  external void enablePurposes(JSArray<JSString> ids);
  external void disablePurposes(JSArray<JSString> ids);
  external void enableVendors(JSArray<JSString> ids);
  external void disableVendors(JSArray<JSString> ids);
  external bool commit();
}
