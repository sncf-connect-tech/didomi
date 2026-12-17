@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:didomi_sdk/didomi_sdk.dart';
import 'package:didomi_sdk/didomi_sdk_web.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/parameters/didomi_initialize_parameters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

@JS('window.didomiOnReady')
external set readyQueue(JSArray<JSFunction>? queue);

void main() {
  ui_web.TestEnvironment.setUp(const ui_web.TestEnvironment.production());
  TestWidgetsFlutterBinding.ensureInitialized();
  final queue = JSArray<JSFunction>();
  final subscriptions = <JSFunction>[];
  final removed = <String>[];
  final calls = <String>[];
  final events = <String, JSFunction>{};
  var collect = true;
  var noticeVisible = false;
  var preferencesVisible = false;

  final sdk = {
    'on': ((String name, JSFunction callback) => events[name] = callback).toJS,
    'addVendorStatusListener': ((String id, JSFunction callback) {
      subscriptions.add(callback);
      return subscriptions.length - 1;
    }).toJS,
    'removeVendorStatusListener': ((String id, int index) {
      removed.add('$id:$index');
    }).toJS,
    'reset': (() => calls.add('reset')).toJS,
    'shouldUserStatusBeCollected': (() => collect).toJS,
    'notice': {
      'isVisible': (() => noticeVisible).toJS,
      'show': (() {
        calls.add('show');
        noticeVisible = true;
        events['notice.shown']!.callAsFunction();
      }).toJS,
      'hide': (() {
        noticeVisible = false;
        events['notice.hidden']!.callAsFunction();
      }).toJS,
    },
    'preferences': {
      'isVisible': (() => preferencesVisible).toJS,
      'show': ((String view) {
        preferencesVisible = true;
        events['preferences.shown']!.callAsFunction();
      }).toJS,
      'hide': (() {
        preferencesVisible = false;
        events['preferences.hidden']!.callAsFunction();
      }).toJS,
    },
  }.jsify();

  final flags = <String>[];
  setUpAll(() async {
    final registrar = Registrar();
    DidomiSdkWeb.registerWith(registrar);
    registrar.registerMessageHandler();
    readyQueue = queue;
    DidomiSdk.addVendorStatusListener('cancelled', (_) => flags.add('cancelled'));
    DidomiSdk.removeVendorStatusListener('cancelled');
    DidomiSdk.addVendorStatusListener('partner', (s) => flags.add('first:${s.enabled}'));
    DidomiSdk.addVendorStatusListener('partner', (s) => flags.add('second:${s.enabled}'));
    await DidomiSdk.initializeWithParameters(DidomiInitializeParameters(apiKey: 'mobile-key'));
    expect(subscriptions, isEmpty);
    queue.toDart.single.callAsFunction(null, sdk);
    expect(await DidomiSdk.isReady, isTrue);
  });
  tearDownAll(() => readyQueue = null);
  setUp(() {
    calls.clear();
    collect = true;
    noticeVisible = false;
    preferencesVisible = false;
  });

  test('only shows a missing notice and forwards each UI transition in order', () async {
    final observed = <String>[];
    final listener = EventListener();
    listener.onShowNotice = () => observed.add('notice shown');
    listener.onHideNotice = () => observed.add('notice hidden');
    listener.onShowPreferences = () => observed.add('preferences shown');
    listener.onHidePreferences = () => observed.add('preferences hidden');
    DidomiSdk.addEventListener(listener);
    addTearDown(() => DidomiSdk.removeEventListener(listener));

    await DidomiSdk.showNotice();
    await DidomiSdk.showNotice();
    expect(await DidomiSdk.isNoticeVisible, isTrue);
    await DidomiSdk.hideNotice();
    expect(await DidomiSdk.isNoticeVisible, isFalse);
    await DidomiSdk.showPreferences();
    expect(await DidomiSdk.isPreferencesVisible, isTrue);
    await DidomiSdk.showNotice();
    expect(await DidomiSdk.isNoticeVisible, isFalse);
    await DidomiSdk.hidePreferences();
    expect(await DidomiSdk.isPreferencesVisible, isFalse);
    collect = false;
    await DidomiSdk.showNotice();
    expect(await DidomiSdk.isNoticeVisible, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(observed, ['notice shown', 'notice hidden', 'preferences shown', 'preferences hidden']);
  });

  test('shares an early subscription, removes index zero and drops stale callbacks', () async {
    final first = subscriptions.single;
    first.callAsFunction(null, {'id': 'partner', 'enabled': true}.jsify());
    await Future<void>.delayed(Duration.zero);
    expect(flags, ['first:true', 'second:true']);

    DidomiSdk.removeVendorStatusListener('partner');
    DidomiSdk.addVendorStatusListener('partner', (s) => flags.add('third:${s.enabled}'));
    await Future<void>.delayed(Duration.zero);
    expect(removed, ['partner:0']);
    expect(subscriptions, hasLength(2));
    first.callAsFunction(null, {'id': 'partner', 'enabled': true}.jsify());
    subscriptions.last.callAsFunction(null, {'id': 'partner', 'enabled': false}.jsify());
    await Future<void>.delayed(Duration.zero);
    expect(flags, ['first:true', 'second:true', 'third:false']);
    DidomiSdk.removeVendorStatusListener('partner');
    await Future<void>.delayed(Duration.zero);
    expect(removed, ['partner:0', 'partner:1']);
  });

  test('requests the notice after reset only if needed and neither layer is visible', () async {
    await DidomiSdk.reset();
    expect(calls, ['reset', 'show']);
    calls.clear();
    noticeVisible = true;
    await DidomiSdk.reset();
    noticeVisible = false;
    preferencesVisible = true;
    await DidomiSdk.reset();
    preferencesVisible = false;
    collect = false;
    await DidomiSdk.reset();
    expect(calls, ['reset', 'reset', 'reset']);
  });
}
