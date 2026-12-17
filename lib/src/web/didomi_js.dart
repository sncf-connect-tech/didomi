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
  @JS('getRequiredPurposes')
  external JSAny? get _getRequiredPurposes;
  bool get canReadPurposes => _getRequiredPurposes.isA<JSFunction>();
  external JSArray<JSObject> getRequiredPurposes();
  @JS('getLanguage')
  external JSAny? get _getLanguage;
  external String? getLanguage();
  String? get language => _getLanguage.isA<JSFunction>() ? getLanguage() : null;
  external JSArray<JSObject> getRequiredVendors([String namespace]);
  external void reset();

  bool get canShowNotice => notice.canShow && preferences.canCheckVisibility;

  /// Unlike Flutter's showNotice, the JS method can reopen a completed notice.
  void showNoticeIfNeeded() {
    if (shouldUserStatusBeCollected() && !notice.isVisible() && !preferences.isVisible()) {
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
  @JS('hide')
  external JSAny? get _hide;
  bool get canHide => _hide.isA<JSFunction>();
  external void hide();
}

extension type PreferencesJs(JSObject _) implements JSObject {
  external void show(String view);
  @JS('isVisible')
  external JSAny? get _isVisible;
  bool get canCheckVisibility => _isVisible.isA<JSFunction>();
  external bool isVisible();
  @JS('hide')
  external JSAny? get _hide;
  bool get canHide => _hide.isA<JSFunction>();
  external void hide();
}

extension type TransactionJs(JSObject _) implements JSObject {
  external void enablePurposes(JSArray<JSString> ids);
  external void disablePurposes(JSArray<JSString> ids);
  external void enableVendors(JSArray<JSString> ids);
  external void disableVendors(JSArray<JSString> ids);
  external bool commit();
}
