import 'dart:js_interop';

import 'didomi_js.dart';

/// One set of SDK callbacks per active Flutter event stream.
class WebEvents {
  WebEvents(this._send);

  final void Function(Map<String, Object?>) _send;
  final _callbacks = <String, JSFunction>{};
  final _vendors = <String, bool?>{};
  DidomiJs? _sdk;

  static const _simpleEvents = {
    'notice.shown': 'onShowNotice',
    'notice.hidden': 'onHideNotice',
    'notice.clickagree': 'onNoticeClickAgree',
    'notice.clickdisagree': 'onNoticeClickDisagree',
    'notice.clickmoreinfo': 'onNoticeClickMoreInfo',
    'notice.clickviewvendors': 'onNoticeClickViewVendors',
    'preferences.shown': 'onShowPreferences',
    'preferences.hidden': 'onHidePreferences',
    'preferences.clickagreetoall': 'onPreferencesClickAgreeToAll',
    'preferences.clickdisagreetoall': 'onPreferencesClickDisagreeToAll',
    'preferences.clickviewvendors': 'onPreferencesClickViewVendors',
    'preferences.clicksavechoices': 'onPreferencesClickSaveChoices',
    'preferences.clickvendorsavechoices': 'onPreferencesClickVendorSaveChoices',
  };

  void attach(DidomiJs sdk) {
    if (_sdk != null) {
      return;
    }
    _sdk = sdk;
    _updateVendors(notify: false);
    for (final event in _simpleEvents.entries) {
      _listen(event.key, (_) => _send({'type': event.value}));
    }
    _listen('consent.changed', (_) {
      _send({'type': 'onConsentChanged'});
      _updateVendors(notify: true);
    });
    for (final action in ['Agree', 'Disagree']) {
      _listen('preferences.clickpurpose${action.toLowerCase()}', (data) {
        final details = data.dartify() as Map;
        final category = details['category'] == true;
        _send({
          'type': 'onPreferencesClick${category ? 'Category' : 'Purpose'}$action',
          (category ? 'categoryId' : 'purposeId'): details['purposeId'],
        });
      });
      _listen('preferences.clickvendor${action.toLowerCase()}', (data) {
        _send({
          'type': 'onPreferencesClickVendor$action',
          'vendorId': (data.dartify() as Map)['vendorId'],
        });
      });
    }
  }

  void _listen(String name, void Function(JSAny?) handler) {
    // Visibility events can be emitted with no argument at all.
    final callback = (([JSAny? data]) => handler(data)).toJS;
    _sdk!.on(name, callback);
    _callbacks[name] = callback;
  }

  void detach() {
    for (final entry in _callbacks.entries) {
      _sdk!.off(entry.key, entry.value);
    }
    _callbacks.clear();
    _sdk = null;
  }

  // The public JS reference documents no counterpart to removeVendorStatusListener.
  // Observe the computed vendor flags on consent changes, using one removable
  // subscription even when several Flutter listeners follow the same vendor.
  void watchVendor(String id) {
    _vendors.putIfAbsent(id, () => _vendorFlags()?[id]?['enabled'] as bool?);
  }

  void unwatchVendor(String id) => _vendors.remove(id);

  Map? _vendorFlags() => (_sdk?.getCurrentUserStatus().dartify() as Map?)?['vendors'] as Map?;

  void _updateVendors({required bool notify}) {
    if (_vendors.isEmpty) {
      return;
    }
    final flags = _vendorFlags();
    for (final id in _vendors.keys) {
      final enabled = flags?[id]?['enabled'] as bool?;
      if (notify && enabled != null && _vendors[id] != enabled) {
        _send({
          'type': 'onVendorStatusChanged',
          'vendorStatus': {'id': id, 'enabled': enabled},
        });
      }
      _vendors[id] = enabled;
    }
  }
}
