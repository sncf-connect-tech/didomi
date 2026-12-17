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
external set readyQueue(JSAny? queue);

void main() {
  ui_web.TestEnvironment.setUp(const ui_web.TestEnvironment.production());
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a failed subscription is rolled back and can be retried', () async {
    final registrar = Registrar();
    DidomiSdkWeb.registerWith(registrar);
    registrar.registerMessageHandler();
    final callbacks = <String, JSFunction>{};
    var fail = true;
    final sdk = {
      'on': ((String event, JSFunction callback) {
        if (fail && event == 'notice.hidden') throw StateError('Failed to subscribe');
        callbacks[event] = callback;
      }).toJS,
      'off': ((String event, JSFunction callback) => callbacks.remove(event)).toJS,
    }.jsify();
    readyQueue = {'push': ((JSFunction fn) => fn.callAsFunction(null, sdk)).toJS}.jsify();
    addTearDown(() => readyQueue = null);

    final errors = <String>[];
    final listener = EventListener()..onError = errors.add;
    DidomiSdk.addEventListener(listener);
    addTearDown(() => DidomiSdk.removeEventListener(listener));
    final parameters = DidomiInitializeParameters(apiKey: 'mobile-key');

    await DidomiSdk.initializeWithParameters(parameters);
    await Future<void>.delayed(Duration.zero);
    expect(await DidomiSdk.isReady, isFalse);
    expect(errors.single, contains('Could not subscribe'));
    expect(callbacks, isEmpty);

    fail = false;
    await DidomiSdk.initializeWithParameters(parameters);
    expect(await DidomiSdk.isReady, isTrue);
    expect(callbacks, contains('consent.changed'));
  });
}
