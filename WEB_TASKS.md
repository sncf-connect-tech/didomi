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

Verified locally with Flutter 3.50.1 and Chrome: 11 tests passed per compiler.
In the live Wasm run, a vendor transaction changed one vendor and no purposes;
repeating it returned `false`. The real-notice run is separate from CI.

## P1 — API coverage and behavior

- [ ] **WEB-05** Confirm the Web SDK contract, then implement `showNotice` and
  `hideNotice`; test visibility and event order.
- [ ] **WEB-06** Implement and test `hidePreferences` and `isPreferencesVisible`
  after confirming support for the Web SDK methods.
- [ ] **WEB-07** Map `requiredPurposes` and `getPurpose` including unknown IDs
  and localized names/descriptions.
- [ ] **WEB-08** Verify `getVendor` across IAB, custom and Didomi namespaces.
  Distinguish source IDs for lookup from unprefixed Didomi IDs for consent.
- [ ] **WEB-09** Handle absent partner names in the example. Show a stable ID
  when no documented name is available, never the literal `null`.
- [ ] **WEB-10** Verify native Web vendor subscription and removal signatures,
  early registration, multiple listeners, and cleanup before switching from
  the current `consent.changed` comparison.
- [ ] **WEB-11** Clarify `reset()` behavior with Didomi. On the test notice,
  collection became necessary immediately but the banner returned on reload.

## P2 — repeatable live checks

- [ ] **WEB-12** Automate the real-notice scenarios with an isolated browser
  profile and test-only configuration. Confirm the notice is displayed: the
  default bot configuration can skip it in headless Chrome. Keep the local
  notice tag out of commits.
