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
  var analyticsEnabled = true;
  var partnerEnabled = false;
  var language = 'fr-CA';
  var vendors = <Map<String, Object>>[];
  const iabVendor = {
    'namespace': 'iab',
    'id': 12,
    'didomiId': 'partner',
    'purposeIds': ['analytics'],
    'featureIds': [12, '0012'],
  };
  var registrations = 0;
  var resetEmitsChange = false;
  final sdk = {
    'on': ((String name, JSFunction callback) {
      callbacks[name] = callback;
    }).toJS,
    'getCurrentUserStatus': (() => {
          'regulation': 'GDPR',
          'user_id': 'visitor',
          'purposes': {
            'analytics': {'enabled': analyticsEnabled}
          },
          'vendors': {
            'partner': {'enabled': partnerEnabled}
          },
        }.jsify()).toJS,
    'shouldUserStatusBeCollected': (() => true).toJS,
    'isUserStatusPartial': (() => true).toJS,
    'notice': {'isVisible': (() => false).toJS},
    'preferences': {'show': ((String view) => calls.add(view)).toJS},
    'reset': (() {
      partnerEnabled = false;
      calls.add('reset');
      if (resetEmitsChange) callbacks['consent.changed']?.callAsFunction();
    }).toJS,
    'setCurrentUserStatus': ((JSObject data) {
      final choices = data.dartify() as Map;
      // Like the hosted SDK, require both objects and replace the whole
      // selection. This fixture has one optional purpose and one vendor.
      final purposes = choices['purposes'] as Map;
      final vendors = choices['vendors'] as Map;
      final analytics = purposes['analytics']?['enabled'] == true;
      final partner = vendors['partner']?['enabled'] == true;
      final changed = analyticsEnabled != analytics || partnerEnabled != partner;
      analyticsEnabled = analytics;
      partnerEnabled = partner;
      calls.add(choices);
      return changed;
    }).toJS,
    'getLanguage': (() => language).toJS,
    'getRequiredPurposes': (() => [
          {
            'id': 'analytics',
            'name': {'fr': 'Statistiques', 'fr-CA': 'Mesure', 'en': 'Analytics'},
            'description': {'fr': 'Audience', 'en': 'Measure visits'},
          },
          {'id': 'cookies', 'name': 'purpose_1_name', 'description': 'purpose_1_description'},
          {'id': 'device', 'name': 'Device', 'description': 'special_feature_2_description'},
        ].jsify()).toJS,
    'getRequiredVendors': (() => vendors.jsify()).toJS,
    'openCurrentUserStatusTransaction': (() {
      var nextAnalytics = analyticsEnabled;
      var nextPartner = partnerEnabled;
      return {
        'enablePurposes': ((JSArray ids) {
          final selection = ids.dartify() as List;
          calls.add(['enable', selection]);
          if (selection.contains('analytics')) nextAnalytics = true;
        }).toJS,
        'disableVendors': ((JSArray ids) {
          final selection = ids.dartify() as List;
          calls.add(['disable', selection]);
          if (selection.contains('partner')) nextPartner = false;
        }).toJS,
        'commit': (() {
          calls.add('commit');
          final changed = nextAnalytics != analyticsEnabled || nextPartner != partnerEnabled;
          analyticsEnabled = nextAnalytics;
          partnerEnabled = nextPartner;
          return changed;
        }).toJS,
      }.jsify();
    }).toJS,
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
  setUp(() {
    calls.clear();
    analyticsEnabled = true;
    partnerEnabled = false;
    language = 'fr-CA';
    resetEmitsChange = false;
    vendors = [iabVendor];
  });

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
    expect(vendor.featureIds, ['12', '0012']);
    expect(vendor.specialFeatureIds, isEmpty);
  });

  test('reads required purposes in the current language without exposing SDK translation keys', () async {
    final purposes = await DidomiSdk.requiredPurposes;
    expect(purposes.map((p) => p.id), ['analytics', 'cookies', 'device']);
    expect(purposes.first.name, 'Mesure');
    expect(purposes.first.descriptionText, 'Audience');
    expect(purposes[1].name, isNull);
    expect(purposes[1].descriptionText, isNull);
    expect(purposes.last.name, 'Device');
    expect(purposes.last.descriptionText, isNull);
    expect((await DidomiSdk.getPurpose('analytics'))!.name, purposes.first.name);
    language = 'de';
    expect((await DidomiSdk.getPurpose('analytics'))!.descriptionText, 'Measure visits');
    expect(await DidomiSdk.getPurpose('unknown'), isNull);
  });

  test('restricts vendor aliases to this notice and returns the canonical Didomi ID', () async {
    vendors.addAll([
      {'namespace': 'custom', 'id': 'c:shop', 'didomiId': 'shop', 'name': 'My shop'},
      {
        'namespace': 'didomi',
        'id': 'search',
        'didomiId': 'search',
        'namespaces': {'iab2': 755}
      },
    ]);
    expect((await DidomiSdk.getVendor('12'))!.id, 'partner');
    expect((await DidomiSdk.getVendor('partner'))!.namespaces!.iab2, '12');
    expect((await DidomiSdk.getVendor('c:shop'))!.id, 'shop');
    expect((await DidomiSdk.getVendor('shop'))!.name, 'My shop');
    expect((await DidomiSdk.getVendor('755'))!.id, 'search');
    expect((await DidomiSdk.getVendor('search'))!.namespaces!.iab2, '755');
    expect(await DidomiSdk.requiredVendorIds, ['partner', 'shop', 'search']);
    expect(await DidomiSdk.getVendor('unknown'), isNull);

    // A canonical vendor ID takes precedence over another vendor's numeric alias.
    vendors.add({'namespace': 'custom', 'id': 'c:12', 'didomiId': '12'});
    expect((await DidomiSdk.getVendor('12'))!.id, '12');
  });

  test('reports unavailable optional SDK methods explicitly', () async {
    for (final call in [
      DidomiSdk.showNotice,
      DidomiSdk.hideNotice,
      DidomiSdk.hidePreferences,
      () => DidomiSdk.isPreferencesVisible,
    ]) {
      await expectLater(call(), throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'unsupported_on_web')));
    }
  });

  test('purpose-only replacement clears previous vendor choices, then returns false when repeated', () async {
    partnerEnabled = true;
    final update = CurrentUserStatus(purposes: {
      'analytics': PurposeStatus(id: 'analytics', enabled: true),
    });
    expect(await DidomiSdk.setCurrentUserStatus(update), isTrue);
    expect(calls.single, {
      'purposes': {
        'analytics': {'id': 'analytics', 'enabled': true}
      },
      'vendors': {},
    });
    final status = await DidomiSdk.currentUserStatus;
    expect(status.purposes!['analytics']!.enabled, isTrue);
    expect(status.vendors!['partner']!.enabled, isFalse);
    expect(await DidomiSdk.setCurrentUserStatus(update), isFalse);
  });

  test('vendor-only replacement sends an empty purposes object', () async {
    final update = CurrentUserStatus(vendors: {
      'partner': VendorStatus(id: 'partner', enabled: true),
    });
    expect(await DidomiSdk.setCurrentUserStatus(update), isTrue);
    expect(calls.single, {
      'purposes': {},
      'vendors': {
        'partner': {'id': 'partner', 'enabled': true}
      },
    });
    expect((await DidomiSdk.currentUserStatus).purposes!['analytics']!.enabled, isFalse);
  });

  test('empty selections and omitted selections send the same replacement', () async {
    expect(await DidomiSdk.setCurrentUserStatus(CurrentUserStatus()), isTrue);
    expect(await DidomiSdk.setCurrentUserStatus(CurrentUserStatus(purposes: {}, vendors: {})), isFalse);
    expect(calls, hasLength(2));
    expect(calls, everyElement(equals({'purposes': {}, 'vendors': {}})));
  });

  test('sends both choices in one call and preserves explicit false values', () async {
    final status = await DidomiSdk.currentUserStatus;
    status.purposes!['analytics']!.enabled = false;
    status.vendors!['partner']!.enabled = true;
    expect(await DidomiSdk.setCurrentUserStatus(status), isTrue);
    expect(calls.single, {
      'purposes': {
        'analytics': {'id': 'analytics', 'enabled': false}
      },
      'vendors': {
        'partner': {'id': 'partner', 'enabled': true}
      },
    });
  });

  test('batches only the final choices into a single JS commit', () async {
    partnerEnabled = true;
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

  test('a targeted transaction keeps other choices and reports repeated commits', () async {
    partnerEnabled = true;
    Future<bool> disablePartner() => DidomiSdk.openCurrentUserStatusTransaction().disableVendor('partner').commit();
    expect(await disablePartner(), isTrue);
    final status = await DidomiSdk.currentUserStatus;
    expect(status.purposes!['analytics']!.enabled, isTrue);
    expect(status.vendors!['partner']!.enabled, isFalse);
    expect(await disablePartner(), isFalse);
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
    partnerEnabled = true;
    callbacks['consent.changed']!.callAsFunction(null, {'action': 'click'}.jsify());
    callbacks['consent.changed']!.callAsFunction();
    await Future<void>.delayed(Duration.zero);
    DidomiSdk.removeVendorStatusListener('partner');
    DidomiSdk.removeEventListener(listener);
    partnerEnabled = false;
    callbacks['consent.changed']!.callAsFunction();
    await Future<void>.delayed(Duration.zero);
    expect(observed, ['shown', 'statistics', 'changed', true, 'changed']);
  });

  for (final emits in [true, false]) {
    test('reset notifies once with cleared choices (SDK emits change: $emits)', () async {
      partnerEnabled = true;
      resetEmitsChange = emits;
      final observed = <bool>[];
      final listener = EventListener();
      listener.onConsentChanged = () async {
        final status = await DidomiSdk.currentUserStatus;
        observed.add(status.vendors!['partner']!.enabled);
      };
      DidomiSdk.addEventListener(listener);
      addTearDown(() => DidomiSdk.removeEventListener(listener));
      await Future<void>.delayed(Duration.zero);
      await DidomiSdk.reset();
      await Future<void>.delayed(Duration.zero);
      expect(observed, [false]);
    });
  }

  test('rejects unsupported initialization even if the SDK is already ready', () async {
    for (final invalid in [
      DidomiInitializeParameters(apiKey: '', isUnderage: true),
      DidomiInitializeParameters(apiKey: '', handleConsentUIAutomatically: false),
      DidomiInitializeParameters(apiKey: '', disableDidomiRemoteConfig: true),
    ]) {
      await expectLater(DidomiSdk.initializeWithParameters(invalid),
          throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'unsupported_configuration')));
    }
    expect(await DidomiSdk.isReady, isTrue);
  });

  test('rejects unsupported operations without changing consent', () async {
    await expectLater(DidomiSdk.setUserAgreeToAll(),
        throwsA(isA<PlatformException>().having((error) => error.code, 'code', 'unsupported_on_web')));
    expect(calls, isEmpty);
  });

  test('fallback detects a reset without consent.changed and ignores duplicate events', () async {
    final observed = <bool>[];
    partnerEnabled = true;
    DidomiSdk.addVendorStatusListener('partner', (v) => observed.add(v.enabled));
    addTearDown(() => DidomiSdk.removeVendorStatusListener('partner'));
    await DidomiSdk.reset();
    callbacks['consent.changed']!.callAsFunction();
    await Future<void>.delayed(Duration.zero);
    expect(observed, [false]);
  });
}
