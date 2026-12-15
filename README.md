Didomi Flutter Plugin
==============================

[Didomi](https://www.didomi.io) is a leading Consent Management Platform that allows companies to collect, store, and leverage user consent under GDPR, CCPA, and other data privacy regulations. This plugin enables Flutter developers to get in compliance and optimize their consent rate and monetization on native mobile apps.

This repository contains the source code and a sample app for the [Didomi](https://www.didomi.io) Flutter
plugin. This plugin enables Flutter developers to use [Didomi](https://www.didomi.io)'s Consent Management Platform on Android, iOS and web.
The plugin provides an interface for collecting consent that is used by your dart code.

# Installation

## Downloads

Check out our [releases](https://github.com/didomi/flutter/releases) for the latest official version of the plugin.

## Documentation

For instructions on installing and using the plugin, please read our documentation:

- [Developer guide](https://developers.didomi.io/cmp/mobile-sdk/flutter).
- [API reference](https://developers.didomi.io/cmp/mobile-sdk/flutter/reference)

## Web (experimental)

Use the same `didomi_sdk` dependency and Dart API as on mobile. Flutter registers
the plugin automatically. The page loads and configures the Didomi Web SDK.

1. Publish a **Web** notice in Didomi Console for your site's domain.
2. Copy the complete tag from **Publish** to the top of `<head>` in your app's
   `web/index.html`, before Flutter and other scripts that need consent signals.
   If the host page already includes the tag, use that instance. See the
   [Web setup guide](https://developers.didomi.io/cmp/web-sdk/getting-started)
   for script ordering and Content Security Policy requirements.
3. Register your listener, then initialize the plugin. Read the initial status in
   `onReady` and refresh it when `onConsentChanged` fires.

```dart
import 'package:didomi_sdk/didomi_sdk.dart';
import 'package:didomi_sdk/entities/current_user_status.dart';
import 'package:didomi_sdk/events/event_listener.dart';
import 'package:didomi_sdk/parameters/didomi_initialize_parameters.dart';

Future<void> startConsent(String apiKey, EventListener listener,
    void Function(CurrentUserStatus) applyStatus) async {
  Future<void> refresh() async => applyStatus(await DidomiSdk.currentUserStatus);

  listener.onReady = refresh;
  listener.onConsentChanged = refresh;
  listener.onError = (message) => print('Didomi: $message');
  DidomiSdk.addEventListener(listener);
  await DidomiSdk.initializeWithParameters(DidomiInitializeParameters(apiKey: apiKey));
  await DidomiSdk.setupUI();
}
```

Call this once at startup with Flutter bindings initialized. Remove the listener
with `DidomiSdk.removeEventListener(listener)` when it is no longer needed.
Provide a way to reopen the preferences, for example a button calling
`DidomiSdk.showPreferences()` after the SDK is ready.

### Web behavior and limitations

- The page tag owns the API key, notice targeting, language, location and SDK
  configuration. Dart parameters do not replace them. `apiKey` remains required
  by the shared constructor. Manual UI, underage and local-only modes are
  rejected with `unsupported_configuration`.
- `initializeWithParameters` attaches once via `window.didomiOnReady`. Its
  future does not indicate readiness. A 20-second timeout reports an error to
  Flutter; a late SDK can still become ready. Do not interpret a timeout as a
  consent decision. `setupUI()` is a no-op: the Web SDK displays the notice.
- Flutter receives [events](https://developers.didomi.io/cmp/web-sdk/reference/events)
  from the time it subscribes to the ready SDK. Earlier interactions, including
  the first `notice.shown`, are not replayed. Use `isNoticeVisible` and
  `currentUserStatus` for the initial state. `onError` covers attachment errors,
  not individual HTTP calls.
- `setCurrentUserStatus` **replaces** the selection, just like on mobile. A
  missing `purposes` or `vendors` map is treated as empty. To preserve other
  choices, use a transaction instead, e.g.
  `await DidomiSdk.openCurrentUserStatusTransaction().disablePurpose('analytics').commit()`.
- `reset()` clears consent. If choices are needed again and neither the notice
  nor preferences are visible, the plugin asks the Web SDK to redisplay the
  notice when the required UI methods are available. The notice configuration
  still applies. Read `currentUserStatus` after reset: the Web SDK may not
  emit `consent.changed` for this operation.
- Use the unprefixed Didomi ID for vendor listeners. Listeners registered before
  readiness are attached once the SDK is ready. Flutter shares a single SDK
  subscription per vendor. `removeVendorStatusListener(id)` removes all Flutter
  listeners for that ID without removing the host page's listeners. When the SDK
  lacks a removable subscription, Flutter compares `enabled` on `consent.changed`
  and after `DidomiSdk.reset()`.

| Area | Supported on web |
| --- | --- |
| Lifecycle | `initializeWithParameters`, `isReady`, `onReady`, `onError`, `setupUI` |
| Consent | `shouldUserStatusBeCollected`, `isUserStatusPartial`, `currentUserStatus`, `applicableRegulation`, `setCurrentUserStatus`, `openCurrentUserStatusTransaction`, `reset` |
| Notice and preferences | `isNoticeVisible`, `showPreferences` (purposes or vendors), SDK-managed buttons |
| Partners | `requiredVendors`, `requiredVendorIds`, `requiredPurposeIds`, vendor counts. Vendor metadata is limited to IDs, names, policy URL, namespaces and purpose/feature lists. |
| Events | Add/remove listeners for lifecycle, consent, vendor status, notice and preferences visibility and supported clicks. |

Other channel operations throw `PlatformException` with code `unsupported_on_web`
once ready. In particular the [Web API](https://developers.didomi.io/cmp/web-sdk/reference/api)
does not promise the boolean result required by `setUserAgreeToAll` and
`setUserDisagreeToAll`; use the built-in buttons. `setLogLevel` is native-only
and throws `UnsupportedError` on web.

# Sample app

Clone this repository and open the `example/` folder.

### Web

Paste your test tag in `example/web/index.html` and run `flutter run -d chrome`
from `example/`. Use a domain targeted by your Web notice. Check the first visit,
acceptance, refusal, page reload, changing preferences and resetting consent.
Without a tag the example displays setup instructions and the timeout message.

From the repository root, exercise the Flutter channels against a simulated
Web SDK without a notice in both JavaScript and WebAssembly:

```sh
flutter test --platform chrome test/web
flutter test --platform chrome --wasm test/web
```

## Integration tests

All test scenarios are located in `example/integration_test/`

### Using Flutter Mobile
```
cd ./example

// Single test
flutter test "integration_test/<FILENAME>.dart"

// Bulk test
flutter test integration_test
```

### Using Espresso (Android)
```
cd ./example/android/

// Single test
./gradlew app:connectedAndroidTest -Ptarget=`pwd`/../integration_test/<FILENAME>.dart

// Bulk test
./gradlew bulk
```

### Using XCTest (iOS)
```
cd ./example/

xcodebuild -workspace ios/Runner.xcworkspace -scheme "RunnerTests" -enableCodeCoverage YES -destination "platform=iOS Simulator,name=iPhone 8,OS=14.5" test
```

# Suggesting improvements

To file bugs, make feature requests, or to suggest other improvements,
please use [Github's issue tracker](https:////github.com/didomi/flutter/issues).

# License

This plugin is [released under the LGPL 3.0 license](LICENSE).

