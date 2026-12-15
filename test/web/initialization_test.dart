@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:didomi_sdk/didomi_sdk.dart';
import 'package:didomi_sdk/didomi_sdk_web.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/parameters/didomi_initialize_parameters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

@JS('window.didomiOnReady')
external set readyQueue(JSArray<JSFunction>? queue);

void main() {
  // As in flutter_web_plugins' own tests, allow real channel communication.
  ui_web.TestEnvironment.setUp(const ui_web.TestEnvironment.production());
  testWidgets('a slow SDK reports a timeout and can still become ready once', (tester) async {
    final registrar = Registrar();
    DidomiSdkWeb.registerWith(registrar);
    registrar.registerMessageHandler();
    final queue = JSArray<JSFunction>();
    readyQueue = queue;
    final events = <String>[];
    final listener = EventListener();
    listener.onError = (_) => events.add('error');
    listener.onReady = () => events.add('ready');
    DidomiSdk.addEventListener(listener);
    DidomiSdk.onReady(() => events.add('callback'));
    final parameters = DidomiInitializeParameters(apiKey: 'mobile-key');
    await DidomiSdk.initializeWithParameters(parameters);
    await DidomiSdk.initializeWithParameters(parameters);
    expect(await DidomiSdk.isReady, isFalse);
    await expectLater(DidomiSdk.currentUserStatus, throwsA(isA<PlatformException>()));
    await tester.pump(const Duration(seconds: 21));
    DidomiSdk.onError(() => events.add('late error'));
    await tester.pump();
    expect(events, ['error', 'late error']);
    final sdk = {'on': ((String event, JSFunction listener) {}).toJS}.jsify();
    queue.toDart.single.callAsFunction(null, sdk);
    await tester.pump();
    expect(await DidomiSdk.isReady, isTrue);
    expect(events, ['error', 'late error', 'ready', 'callback']);
    DidomiSdk.removeEventListener(listener);
    readyQueue = null;
  }, semanticsEnabled: false);
}
