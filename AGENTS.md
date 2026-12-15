# iCloud Storage Plus

This is a Flutter plugin for local file operations in an Apple-managed iCloud
Drive ubiquity container on iOS and macOS. Document storage and syncing
through iCloud Drive is the core and comes first. The plugin may also cover
other features iCloud supports, such as the key-value store
(`NSUbiquitousKeyValueStore`) and the separate CloudKit sync bridge described
below. App UI, theming, routing, and telemetry policy are out of scope except
when editing the example app.

## Ownership

For document storage, the plugin owns container resolution, public argument and
path validation, local file operations, and the Dart/Flutter platform boundary.
Resolve the container off the main thread and prevent access outside it.
Coordinate document operations with Foundation APIs such as
`NSFileCoordinator`, `UIDocument`, or `NSDocument` where appropriate. Update
both iOS and macOS for native features.

Apple owns sync scheduling, retries, materialization, upload/download state,
metadata freshness, eviction, and document conflicts. Do not introduce a sync
engine, readiness engine, retry scheduler, freshness policy, conflict manager,
stale-write guard, compare-before-write protocol, or telemetry pipeline into
document storage.

`startDownloadingUbiquitousItem(at:)` requests local materialization. It does not
promise that an item becomes `.current` within a plugin-defined deadline.
Do not add timeouts, watchdogs, polling loops, or status APIs to enforce one.

For reads, use the local bytes Apple makes available. Offline operation is not
a failure when local bytes exist. If bytes are absent, let the actual Foundation
operation determine the outcome. For writes and replaces, perform the local
coordinated operation without plugin-owned `.current` waits.

Check iCloud availability with `icloudAvailable()` before operations. Use
`FileManager.fileExists(atPath:)` on the container URL for existence checks,
not `NSMetadataQuery`.

## CloudKit sync bridge

The CloudKit sync bridge is a separate, thin module that wraps `CKSyncEngine`
for the CloudKit private database. It lives in `lib/cloudkit_sync.dart`,
`lib/src/cloudkit_sync/`, and `Sources/icloud_storage_plus_cloudkit/` on each
platform, and it has its own method channel. It shares no types, state, queues,
or errors with document storage. Neither side imports the other; the only
shared point is a marked registration call in the plugin entry point. The
bridge uses CloudKit only and never reads or writes the ubiquity container.

The bridge owns the CloudKit boundary. It creates the engine from the app's
saved state and forwards each engine event that carries data or results to
Dart one at a time, waiting until Dart has handled it. The will/did fetch and
send lifecycle events are not forwarded. It asks Dart for the records in each batch the engine
sends, and it converts records, system fields, and assets across the channel.
It also uploads and downloads single assets on demand, outside the engine.
Apple's `CKSyncEngine` owns scheduling, retries, paging, push, and account
monitoring. The app owns every sync decision: what to send, how to resolve
conflicts, how to apply records, how to handle zones, and how to react to
account changes. Do not add sync policy, conflict handling, retry loops, or
persistence to the bridge.

The bridge requires iOS 17 or macOS 14; the package minimums do not change. The
bridge is Apple-only and talks to its method channel directly, without a
platform interface. Its channel contract follows `CKSyncEngine`'s events;
extend it only when a `CKSyncEngine` API needs it.

## Errors and public contracts

Report failures the plugin owns: invalid arguments, unsupported platforms,
method-channel contract violations, container resolution, path validation, and
actual Foundation/file operation failures.

Downloading, uploading, eviction, placeholders, metadata lag, and an item not
being `.current` are not plugin-created errors. Do not wrap them in exceptions,
demote them to warnings, or capture and ignore them. Remove those error paths.
Do not add Sentry reporting, breadcrumbs, or app telemetry to this public plugin.

When native failure translation is required at the Flutter boundary, catch
narrowly and preserve the original native domain, code, and details. Do not
catch merely to log or satisfy a typed-exception convention.

Do not introduce broad state/error taxonomies, result models, companion status
APIs, channel payload contracts, compatibility shims, or duplicate APIs without
an explicit request for that design. If the approved public contract changes,
update it directly and require callers to update.

Keep private app names, private Sentry events, and private production telemetry
out of public documentation and plans.

## Decisions and completion

Before designing iCloud policy, distinguish a local file operation from an
attempt to manage Apple's sync lifecycle. For uncertain Apple behavior, consult
[Apple's Foundation/iCloud documentation](https://developer.apple.com/documentation/foundation/icloud).
Verify unfamiliar APIs against official documentation for the resolved version.
For Swift or CloudKit work, use the `axiom-data` (cloud sync, CloudKit) and
`swift-concurrency-pro` skills, use `axiom-audit-icloud` to audit iCloud code,
and check the change against Swift and CloudKit best practice, including Apple's
[`sample-cloudkit-sync-engine`](https://github.com/apple/sample-cloudkit-sync-engine).

Complete requested changes through affected local checks and fix failures caused
by the change without asking for approval at each step. Report unrelated failures
without expanding scope. Ask only when a missing decision changes the public
contract, project scope, or approved ownership boundary.


For Flutter widget, layout, or platform behavior, use the
[Flutter docs](https://docs.flutter.dev/) and [API reference](https://api.flutter.dev/).
For Dart language or core-library behavior, use the
[Dart language docs](https://dart.dev/language) and [API reference](https://api.dart.dev/).
For plugin platform boundaries, use the
[Flutter plugin docs](https://docs.flutter.dev/packages-and-plugins/developing-packages).
For package APIs, use `https://pub.dev/documentation/PACKAGE/VERSION/` with the
resolved version in `pubspec.lock`. Use live official docs, not downloaded copies.

## Verification

Unit tests should check real plugin rules and edge cases, not repeat their own
setup or implementation. They do not prove end-to-end native file behavior.
For runtime verification, exercise the example app on a supported physical
device or simulator while capturing debug and platform logs. Use
[Patrol](https://patrol.leancode.co/documentation) for repeatable Flutter/native
integration tests, [Marionette](https://github.com/leancodepl/marionette_mcp/blob/main/docs/getting-started.md)
for widget-key-based interaction with a running debug app, or computer use.
Choose the method that proves the changed behavior; do not require every method.

Use `flutter analyze`, `flutter test`, and targeted native tests for native code
that changed. Example-app changes may need widget or integration tests.
Generate code only when changed generated inputs require it.

Before you commit, run `flutter pub get` once, then `scripts/check.sh`. It
needs Flutter, `uv`, Node.js, and swift-format 604.0.0
(`brew install swift-format`), and CI runs it on every pull request. To run
it on each commit, enable the hook with `git config core.hooksPath .githooks`.
The script fails when Dart code is not `dart format` output, when Swift code
under `ios/` or `macos/` is not `swift-format format` output, when `flutter
analyze` reports an issue, when a function's cyclomatic complexity (number of
independent code paths) is above 15, when more than 6% of Dart and Swift lines
are copied (the `macos/` mirror of `ios/` is skipped), when a Dart or Swift
file is over 3000 lines or any file is over 512 KB, or when a `TODO`, `FIXME`,
or `HACK` comment has no GitHub issue link. When a function is too complex,
split it. Remove its entry from `scripts/lizard-baseline.txt` once it is split,
and never add entries.

Tests should cover argument validation, path handling, method-channel behavior,
and local file-operation decisions. Do not invent native payload-emission tests,
channel payload contracts, or sync simulations for Apple-owned behavior.
CloudKit sync bridge tests cover channel encoding and decoding, argument
validation, and one-at-a-time event delivery; they do not simulate CloudKit
sync. Do not require top-level `swift build` unless the changed code belongs to
a Swift package that supports it. Do not require post-release Sentry validation
for this plugin.

Preserve unrelated files and local changes. Keep Dart API and platform ownership
separate; platform implementations extend the platform interface and verify its
token. Follow the repository's existing analysis configuration.

## Coding principles

- Validate unknown values once at the boundary that owns them. Pass typed values inward instead of repeating `typeof value === "object"` and property-existence checks. Do not defensively revalidate values already guaranteed by a schema, constructor, or internal type.
- Do not extract single-use helpers preemptively. Inline the logic at the call site unless the helper is reused, hides a genuinely complex boundary, or has a clear independent name that improves the caller.
- Before adding complexity for a speculative or vanishingly unlikely race or security edge case, explain the concrete failure mode, likelihood, and complexity cost to the user and get their buy-in. Do not silently expand scope for theoretical robustness.
- Test actual implementation, do not duplicate logic into tests
- Add comments for non-obvious constraints and surprising behavior, not for obvious assignments or control flow.
