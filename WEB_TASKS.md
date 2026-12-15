# Flutter Web tasks

Use the task IDs when resuming work. Check off an item only after its stated
behavior has been verified. Run the Chrome tests in both modes (see [README](README.md#web)).

## P0 — consent and WebAssembly

- [x] **WEB-01** Match the native `setCurrentUserStatus` replacement contract:
  send both maps, including empty ones, and return the SDK's change flag.
  Use transactions for targeted edits. See the [mobile test after accepting all](example/integration_test/set_current_user_status_test.dart#L326).
- [x] **WEB-02** Make the simulated SDK require both maps. Test purposes only,
  vendors only, empty and full replacements, unchanged results and targeted edits.
- [x] **WEB-03** Run the Chrome suite with `--wasm` in CI as well as JavaScript.
  Keep integer IDs identical across runtimes and preserve string IDs like `0012`.
- [x] **WEB-04** Exercise the real notice in a Wasm release build. Verify
  `dart.tool.dart2wasm`, first visit, acceptance, preferences, refusal, reload,
  replacements and targeted changes through the Dart API.

Verified locally with Flutter 3.50.1 and Chrome in both compilation modes.
In the live Wasm run, a vendor transaction changed one vendor and no purposes;
repeating it returned `false`. The real-notice run is separate from CI.

## P1 — improvements to existing behavior

- [x] **WEB-09** Use the Didomi ID as the display label when a partner name
  is missing in the example. Verify the visible result on the real notice.
- [x] **WEB-10** Share one subscription per vendor, verify early registration,
  removal by index and host listener isolation. Keep a fallback for SDKs
  without removable subscriptions.
- [x] **WEB-11** Handle `reset()` without requiring a reload. Ask the SDK to
  display the notice only if collection is needed and neither layer is open.

Live Wasm check: all 34 unnamed vendors displayed their IDs. Two early Flutter
listeners received each change once, and unsubscribing preserved the host
page's listener. Each of two resets redisplayed the notice exactly once.

## P1 — additional APIs

- [x] **WEB-05** Confirm the Web SDK contract, then implement `showNotice` and
  `hideNotice`; test visibility and event order.
- [x] **WEB-06** Implement and test `hidePreferences` and `isPreferencesVisible`
  after confirming support for the Web SDK methods.
- [x] **WEB-07** Map `requiredPurposes` and `getPurpose` including unknown IDs
  and localized names/descriptions.
- [x] **WEB-08** Verify `getVendor` across IAB, custom and Didomi namespaces.
  Distinguish source IDs for lookup from unprefixed Didomi IDs for consent.

Live Wasm check: verified the notice guard after acceptance, visibility events
for both preference views, 14 required purposes and 154 ID lookups for 77
vendors across all three namespaces. The SDK supplied localized custom text
and unresolved IAB keys; the sample displays the purpose ID when text is absent.

## P2 — repeatable live checks

- [ ] **WEB-12** Automate the real-notice scenarios with an isolated browser
  profile and test-only configuration. Confirm the notice is displayed: the
  default bot configuration can skip it in headless Chrome. Keep the local
  notice tag out of commits.
