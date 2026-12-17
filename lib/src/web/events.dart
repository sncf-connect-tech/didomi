import 'dart:js_interop';

import 'didomi_js.dart';

/// One set of SDK callbacks per active Flutter event stream.
class WebEvents {
  WebEvents(this._send);

  final void Function(Map<String, Object?>) _send;
  final _callbacks = <String, JSFunction>{};
  final _vendors = <String, _VendorWatch>{};
  DidomiJs? _sdk;
  bool _resetting = false;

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
    for (final entry in _vendors.entries) {
      _subscribe(entry.key, entry.value);
    }
    _refreshVendorFlags(notify: false);
    for (final event in _simpleEvents.entries) {
      _listen(event.key, (_) => _send({'type': event.value}));
    }
    _listen('consent.changed', (_) {
      if (!_resetting) _consentChanged();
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

  // The SDK may or may not emit consent.changed during reset. Publish once
  // after the reset, when consumers can read the cleared status.
  void reset(DidomiJs sdk) {
    _resetting = true;
    try {
      sdk.reset();
    } finally {
      _resetting = false;
    }
    _consentChanged();
  }

  void _consentChanged() {
    _send({'type': 'onConsentChanged'});
    _refreshVendorFlags();
  }

  void _listen(String name, void Function(JSAny?) handler) {
    // Visibility events can be emitted with no argument at all.
    final callback = (([JSAny? data]) => handler(data)).toJS;
    _sdk!.on(name, callback);
    _callbacks[name] = callback;
  }

  void detach() {
    for (final entry in _vendors.entries) {
      _unsubscribe(entry.key, entry.value);
    }
    for (final entry in _callbacks.entries) {
      _sdk!.off(entry.key, entry.value);
    }
    _callbacks.clear();
    _sdk = null;
  }

  // EventsHandler fans out one Web subscription to all listeners for this ID.
  void watchVendor(String id) {
    if (_vendors.containsKey(id)) {
      return;
    }
    final watch = _VendorWatch();
    _vendors[id] = watch;
    _subscribe(id, watch);
    if (watch.index == null) {
      watch.enabled = _vendorFlags()?[id]?['enabled'] as bool?;
    }
  }

  void unwatchVendor(String id) {
    final watch = _vendors.remove(id);
    if (watch != null) {
      _unsubscribe(id, watch);
    }
  }

  void _subscribe(String id, _VendorWatch watch) {
    final sdk = _sdk;
    if (sdk == null || !sdk.supportsVendorListeners) {
      return;
    }
    final index = sdk.addVendorStatusListener(
        id,
        ((JSObject status) {
          if (watch.index != null && _vendors[id] == watch) {
            _send({'type': 'onVendorStatusChanged', 'vendorStatus': status.dartify()});
          }
        }).toJS);
    if (index >= 0) {
      watch.index = index;
    }
  }

  void _unsubscribe(String id, _VendorWatch watch) {
    final index = watch.index;
    if (index != null) {
      watch.index = null;
      _sdk!.removeVendorStatusListener(id, index);
    }
  }

  Map? _vendorFlags() => (_sdk?.getCurrentUserStatus().dartify() as Map?)?['vendors'] as Map?;

  // SDKs without a removable vendor listener need a snapshot on consent
  // changes and on reset, which does not always emit consent.changed.
  void _refreshVendorFlags({bool notify = true}) {
    final fallback = _vendors.entries.where((entry) => entry.value.index == null);
    if (fallback.isEmpty) {
      return;
    }
    final flags = _vendorFlags();
    for (final entry in fallback) {
      final id = entry.key;
      final enabled = flags?[id]?['enabled'] as bool?;
      if (notify && enabled != null && entry.value.enabled != enabled) {
        _send({
          'type': 'onVendorStatusChanged',
          'vendorStatus': {'id': id, 'enabled': enabled},
        });
      }
      entry.value.enabled = enabled;
    }
  }
}

class _VendorWatch {
  int? index;
  bool? enabled;
}
