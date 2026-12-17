@TestOn('vm')
library;

import 'package:didomi_sdk/constants.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/events/events_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a listener can remove itself while an event is dispatched', () {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(eventsChannelName), (call) async => null);
    final handler = EventsHandler(const MethodChannel(methodsChannelName));
    final received = <String>[];
    final once = EventListener();
    once.onConsentChanged = () {
      received.add('first');
      handler.removeEventListener(once);
    };
    final other = EventListener();
    other.onConsentChanged = () => received.add('second');
    handler.addEventListener(once);
    handler.addEventListener(other);
    handler.handleDidomiEvent({'type': 'onConsentChanged'});
    handler.handleDidomiEvent({'type': 'onConsentChanged'});
    expect(received, ['first', 'second', 'second']);
  });
}
