@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:didomi_sdk/didomi_sdk.dart';
import 'package:didomi_sdk/didomi_sdk_web.dart';
import 'package:didomi_sdk/entities/current_user_status.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/parameters/didomi_initialize_parameters.dart';
import 'package:didomi_sdk/preferences_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

@JS('window.didomiOnReady')
external set readyQueue(JSAny? queue);

void main() {
  // As in flutter_web_plugins' own tests, allow real channel communication.
  ui_web.TestEnvironment.setUp(const ui_web.TestEnvironment.production());
  TestWidgetsFlutterBinding.ensureInitialized();
  final parameters = DidomiInitializeParameters(apiKey: 'mobile-key');
  final callbacks = <String, JSFunction>{};
  final calls = <Object?>[];
  var enabled = false;
  var registrations = 0;
  final sdk = {
    'on': ((String name, JSFunction callback) {
      callbacks[name] = callback;
    }).toJS,
    'getCurrentUserStatus': (() => {
          'regulation': 'GDPR',
          'user_id': 'visitor',
          'purposes': {
            'analytics': {'enabled': true}
          },
          'vendors': {
            'partner': {'enabled': enabled}
          },
        }.jsify()).toJS,
    'shouldUserStatusBeCollected': (() => true).toJS,
    'isUserStatusPartial': (() => true).toJS,
    'notice': {'isVisible': (() => false).toJS},
    'preferences': {'show': ((String view) => calls.add(view)).toJS},
    'reset': (() => calls.add('reset')).toJS,
    'setCurrentUserStatus': ((JSObject data) {
      calls.add(data.dartify());
      return false;
    }).toJS,
    'getRequiredVendors': (() => [
          {
            'namespace': 'iab',
            'id': 12,
            'didomiId': 'partner',
            'purposeIds': ['analytics']
          },
        ].jsify()).toJS,
    'openCurrentUserStatusTransaction': (() => {
          'enablePurposes': ((JSArray ids) => calls.add(['enable', ids.dartify()])).toJS,
          'disableVendors': ((JSArray ids) => calls.add(['disable', ids.dartify()])).toJS,
          'commit': (() {
            calls.add('commit');
            return true;
          }).toJS,
        }.jsify()).toJS,
  }.jsify();

  setUpAll(() async {
    final registrar = Registrar();
    DidomiSdkWeb.registerWith(registrar);
    registrar.registerMessageHandler();
    // Model the page's existing queue delivering the loaded SDK synchronously.
    readyQueue = {
      'push': ((JSFunction callback) {
        registrations++;
        callback.callAsFunction(null, sdk);
      }).toJS
    }.jsify();
    final ready = Completer<void>();
    final listener = EventListener()..onReady = ready.complete;
    DidomiSdk.addEventListener(listener);
    await DidomiSdk.initializeWithParameters(parameters);
    await ready.future.timeout(const Duration(seconds: 5));
    DidomiSdk.removeEventListener(listener);
  });

  tearDownAll(() => readyQueue = null);
  setUp(calls.clear);

  test('attaches once, including late onReady subscriptions', () async {
    await DidomiSdk.initializeWithParameters(parameters);
    await DidomiSdk.setupUI();
    final lateReady = Completer<void>();
    DidomiSdk.onReady(lateReady.complete);
    await lateReady.future.timeout(const Duration(seconds: 5));
    expect(registrations, 1);
    expect(await DidomiSdk.isReady, isTrue);
    expect(await DidomiSdk.isNoticeVisible, isFalse);
    expect(await DidomiSdk.shouldUserStatusBeCollected, isTrue);
    expect(await DidomiSdk.isUserStatusPartial, isTrue);
    await DidomiSdk.showPreferences();
    await DidomiSdk.showPreferences(view: PreferencesView.vendors);
    await DidomiSdk.reset();
    expect(calls, ['purposes', 'vendors', 'reset']);
  });

  test('keeps Didomi identifiers distinct from IAB IDs', () async {
    final status = await DidomiSdk.currentUserStatus;
    final vendor = (await DidomiSdk.requiredVendors).single;
    expect(status.userId, 'visitor');
    expect(status.regulation, 'gdpr');
    expect(status.purposes!['analytics']!.enabled, isTrue);
    expect(vendor.namespaces!.iab2, '12');
    expect(vendor.id, 'partner');
    expect(status.vendors![vendor.id]!.id, 'partner');
    expect(vendor.featureIds, isEmpty);
  });

  test('passes a partial update and preserves an unchanged result', () async {
    final update = CurrentUserStatus(purposes: {
      'analytics': PurposeStatus(id: 'analytics', enabled: true),
    });
    expect(await DidomiSdk.setCurrentUserStatus(update), isFalse);
    expect(calls.single, {
      'purposes': {
        'analytics': {'id': 'analytics', 'enabled': true}
      },
    });
  });

  test('batches only the final choices into a single JS commit', () async {
    final transaction = DidomiSdk.openCurrentUserStatusTransaction()
      ..disablePurpose('analytics')
      ..enablePurpose('analytics')
      ..disableVendor('partner');
    expect(calls, isEmpty);
    expect(await transaction.commit(), isTrue);
    expect(calls, [
      [
        'enable',
        ['analytics']
      ],
      [
        'disable',
        ['partner']
      ],
      'commit',
    ]);
  });

  test('dispatches categories and only changed, subscribed vendor flags', () async {
    final observed = <Object>[];
    final listener = EventListener();
    listener.onShowNotice = () => observed.add('shown');
    listener.onConsentChanged = () => observed.add('changed');
    listener.onPreferencesClickCategoryAgree = (id) => observed.add(id);
    DidomiSdk.addEventListener(listener);
    DidomiSdk.addVendorStatusListener('partner', (v) => observed.add(v.enabled));
    await Future<void>.delayed(Duration.zero);
    callbacks['notice.shown']!.callAsFunction();
    callbacks['preferences.clickpurposeagree']!
        .callAsFunction(null, {'category': true, 'purposeId': 'statistics'}.jsify());
    enabled = true;
    callbacks['consent.changed']!.callAsFunction(null, {'action': 'click'}.jsify());
    callbacks['consent.changed']!.callAsFunction();
    await Future<void>.delayed(Duration.zero);
    DidomiSdk.removeVendorStatusListener('partner');
    DidomiSdk.removeEventListener(listener);
    enabled = false;
    callbacks['consent.changed']!.callAsFunction();
    await Future<void>.delayed(Duration.zero);
    expect(observed, ['shown', 'statistics', 'changed', true, 'changed']);
  });

  test('rejects unsupported operations without changing consent', () async {
    await expectLater(DidomiSdk.setUserAgreeToAll(),
        throwsA(isA<PlatformException>().having((error) => error.code, 'code', 'unsupported_on_web')));
    expect(calls, isEmpty);
  });
}
