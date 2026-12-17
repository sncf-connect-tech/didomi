import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

import 'constants.dart';
import 'src/web/consent.dart';
import 'src/web/didomi_js.dart';
import 'src/web/events.dart';

/// Web implementation of the Didomi plugin, registered by Flutter.
class DidomiSdkWeb {
  DidomiSdkWeb._() {
    _stream.onListen = _onListen;
    _stream.onCancel = _events.detach;
  }

  static void registerWith(Registrar registrar) {
    final plugin = DidomiSdkWeb._();
    const codec = StandardMethodCodec();
    MethodChannel(methodsChannelName, codec, registrar).setMethodCallHandler(plugin._handle);
    PluginEventChannel<Map<String, Object?>>(eventsChannelName, codec, registrar).setController(plugin._stream);
  }

  final _stream = StreamController<Map<String, Object?>>.broadcast();
  late final _events = WebEvents(_stream.add);
  DidomiJs? _sdk;
  Timer? _timeout;
  String? _error;
  Map<String, Object?>? _pendingLifecycle;
  bool _waitingForReady = false;
  bool _waitingForError = false;

  void _onListen() {
    final sdk = _sdk;
    if (sdk != null && !_attach(sdk)) return;
    _flushCallbacks();
  }

  // Both init orders must roll back partial subscriptions on failure.
  bool _attach(DidomiJs sdk) {
    try {
      _events.attach(sdk);
      return true;
    } catch (error) {
      _events.detach();
      _fail('Could not subscribe to Didomi Web SDK events: $error');
      return false;
    }
  }

  // PluginEventChannel subscribes asynchronously. A ready callback may run
  // synchronously, before that subscription, or be requested after readiness.
  void _flushCallbacks() {
    if (!_stream.hasListener) {
      return;
    }
    final pending = _pendingLifecycle;
    if (pending != null) {
      _pendingLifecycle = null;
      _stream.add(pending);
    }
    if (_waitingForReady && _sdk != null) {
      _waitingForReady = false;
      _stream.add({'type': 'onReadyCallback'});
    }
    if (_waitingForError && _error != null) {
      _waitingForError = false;
      _stream.add({'type': 'onErrorCallback'});
    }
  }

  void _initialize() {
    if (_sdk != null || _timeout != null) {
      return;
    }
    _error = null;
    _pendingLifecycle = null;
    _timeout = Timer(const Duration(seconds: 20), () {
      _fail('Timed out waiting for Didomi. Check the Web notice tag in the page head.');
    });
    try {
      whenDidomiReady(_ready);
    } catch (error) {
      _fail('Could not connect to the Didomi Web SDK: $error');
    }
  }

  void _ready(DidomiJs sdk) {
    if (_sdk != null) {
      return;
    }
    _timeout?.cancel();
    _timeout = null;
    if (_stream.hasListener && !_attach(sdk)) return;
    _error = null;
    _sdk = sdk;
    _pendingLifecycle = {'type': 'onReady'};
    _flushCallbacks();
  }

  void _fail(String message) {
    _timeout?.cancel();
    _timeout = null;
    _sdk = null;
    _error = message;
    _pendingLifecycle = {'type': 'onError', 'message': message};
    _flushCallbacks();
  }

  Future<Object?> _handle(MethodCall call) async {
    final args = call.arguments as Map? ?? const {};
    switch (call.method) {
      case 'initialize':
      case 'initializeWithParameters':
        final parameters = args['jsonDidomiInitializeParameters'] as Map? ?? args;
        if (parameters['handleConsentUIAutomatically'] == false ||
            parameters['isUnderage'] == true ||
            parameters['disableDidomiRemoteConfig'] == true) {
          throw PlatformException(
              code: 'unsupported_configuration',
              message:
                  'Configure the Web notice in Didomi Console. Manual UI, underage and local-only modes are not supported.');
        }
        _initialize();
        return null;
      case 'isReady':
        return _sdk != null;
      case 'onReady':
        _waitingForReady = true;
        _flushCallbacks();
        return null;
      case 'onError':
        _waitingForError = true;
        _flushCallbacks();
        return null;
      case 'setupUI':
        // The Web SDK displays its own notice as part of page initialization.
        return null;
      case 'listenToVendorStatus':
        _events.watchVendor(args['vendorId'] as String);
        return null;
      case 'stopListeningToVendorStatus':
        _events.unwatchVendor(args['vendorId'] as String);
        return null;
    }

    final sdk = _sdk;
    if (sdk == null) {
      throw PlatformException(
          code: call.method, message: 'Didomi SDK is not ready. Use the onReady callback to access this method.');
    }
    switch (call.method) {
      case 'shouldUserStatusBeCollected':
        return sdk.shouldUserStatusBeCollected();
      case 'isUserStatusPartial':
        return sdk.isUserStatusPartial();
      case 'showNotice':
        if (!sdk.canShowNotice) break;
        sdk.showNoticeIfNeeded();
        return null;
      case 'hideNotice':
        if (!sdk.notice.canHide) break;
        sdk.notice.hide();
        return null;
      case 'isNoticeVisible':
        return sdk.notice.isVisible();
      case 'showPreferences':
        sdk.preferences.show(args['view'] as String);
        return null;
      case 'hidePreferences':
        if (!sdk.preferences.canHide) break;
        sdk.preferences.hide();
        return null;
      case 'isPreferencesVisible':
        if (!sdk.preferences.canCheckVisibility) break;
        return sdk.preferences.isVisible();
      case 'getCurrentUserStatus':
        return currentStatus(sdk);
      case 'getApplicableRegulation':
        return currentStatus(sdk)['regulation'] as String;
      case 'setCurrentUserStatus':
        // This is a replacement, just like the Android and iOS bridges. The
        // Web SDK enumerates both maps even if only one was supplied in Dart.
        final choices = {
          'purposes': args['purposes'] ?? const {},
          'vendors': args['vendors'] ?? const {},
        };
        return sdk.setCurrentUserStatus(choices.jsify() as JSObject);
      case 'commitCurrentUserStatusTransaction':
        return commitTransaction(sdk, args);
      case 'getRequiredPurposeIds':
        return sdk.getRequiredPurposeIds().dartify();
      case 'getRequiredPurposes':
        if (!sdk.canReadPurposes) break;
        return requiredPurposes(sdk).toList();
      case 'getPurpose':
        if (!sdk.canReadPurposes) break;
        final id = args['purposeId'] as String;
        return requiredPurposes(sdk).where((purpose) => purpose['id'] == id).firstOrNull;
      case 'getRequiredVendors':
        return requiredVendors(sdk);
      case 'getVendor':
        return requiredVendor(sdk, args['vendorId'] as String);
      case 'getRequiredVendorIds':
        return requiredVendors(sdk).map((v) => v['id']).toList();
      case 'getTotalVendorCount':
        return sdk.getRequiredVendors().toDart.length;
      case 'getIabVendorCount':
        return sdk.getRequiredVendors('iab').toDart.length;
      case 'getNonIabVendorCount':
        return sdk.getRequiredVendors().toDart.length - sdk.getRequiredVendors('iab').toDart.length;
      case 'reset':
        _events.reset(sdk);
        if (sdk.canShowNotice) sdk.showNoticeIfNeeded();
        return null;
    }
    throw PlatformException(
        code: 'unsupported_on_web', message: '${call.method} is not supported by Didomi Flutter on web.');
  }
}
