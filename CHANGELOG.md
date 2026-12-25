# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.7.4] - 2026-12-25

### Fixed

- Android: a failed read or write of the cache key could clear everything the
  host app keeps in `flutter_secure_storage` 10 or later, whose default is to
  reset the shared store on an error. The stored data is now kept, and the
  session is not cached.

## [0.7.3] - 2026-12-16

### Added

- `WhoopProvider.listConnections` and `GarminProvider.listConnections` list
  the user's vendor connections (`GET /connections`) as `VendorConnection`s,
  each with a `VendorConnectionStatus`: `active`, `revoked`, `transferred`, or
  `unknown` for a status this version does not know. A caller that signs with
  a device proof only sees connections that device completed.
- `WhoopProvider.listDevices` and `GarminProvider.listDevices` list the
  devices bound to the user's connection (`GET /connections/{vendor}/devices`)
  as `VendorConnectionDevices`. Each `VendorBoundDevice` has its platform, when
  it was bound, and `current` for the requesting device. They return `null`
  for `404 connection not found`, which the service also answers when this
  device is not bound to the connection.
- `VendorConnectionsException` for any other failed reply.

## [0.7.2] - 2026-12-09

### Changed

- `WhoopProvider.disconnect` and `GarminProvider.disconnect` now return
  `Future<VendorDisconnectOutcome>` instead of `Future<void>`. Existing
  `await provider.disconnect(id)` calls are unaffected; a class that
  implements or overrides either provider must update its signature.

### Added

- `WhoopProvider.disconnect` and `GarminProvider.disconnect` take an optional
  `scope`: `VendorDisconnectScope.all` (the default, removes the whole
  connection) or `VendorDisconnectScope.device` (unbinds only this device).
  A device-scoped disconnect returns `VendorDisconnectOutcome.deviceUnbound`.
- `disconnect` takes an optional `deviceId`, sent as `device_id`. The wear
  service requires it for a device-scoped disconnect from a caller that
  authenticates with an API key; without it that request fails with `400`.

### Fixed

- **A failed WHOOP or Garmin disconnect no longer looks like success.**
  `WhoopProvider.disconnect` and `GarminProvider.disconnect` now accept the
  wear service's documented outcomes, `200` (disconnected), `202`
  (`revocation_pending`) and `404` (`connection not found`, already
  disconnected), and return them as a `VendorDisconnectOutcome`. Any other
  response, including a gateway `404` for a missing route, throws a
  `VendorDisconnectException` with the HTTP status and keeps the stored user
  id, because the connection may still exist on the server. Before, `404` and
  `202` were failures, and the thrown `Exception` carried only the response
  body, so a caller could not tell "already gone" from "refused".
- `WhoopProvider.disconnect` now clears the stored user id on success, as
  `GarminProvider.disconnect` already did.
- A failed WHOOP data fetch (recovery, sleep, workouts, cycles) now throws
  an `Exception` whose message carries the HTTP status, for example
  `WHOOP sleep fetch failed (status=404): ...`, so a caller can tell a
  missing connection from a transient failure. Before, the message was the
  bare response body.
- **WHOOP range reads no longer drop all data when the newest record is
  more than 24 hours old.** `fetchRecovery`, `fetchSleep`, `fetchWorkouts`
  and `fetchCycles` threw "WHOOP data is stale" and discarded the whole
  response, so a 45-day backfill returned nothing until the latest sleep was
  scored. They now log a warning and return the records. The freshness check
  right after connecting still reports stale data.

## [0.7.1] - 2026-11-25

### Fixed

- **In-bed time no longer counts as sleep.** A night with only `SLEEP_IN_BED`
  records (no stages, no asleep samples), such as a bedtime schedule with no
  sleep tracker, now reports `totalAsleepMinutes` 0 instead of its time in bed.
  Its span is still reported. Health Connect sleep sessions still count when
  nothing inside them says asleep.

## [0.7.0] - 2026-11-12

### Changed
- Android `compileSdk` raised to 36, so apps no longer need to force it.

### Added
- **Health Connect history access.** `HealthAdapter.isHistoryAvailable()`,
  `isHistoryAuthorized()` and `requestHistoryAuthorization()`. Without the
  `READ_HEALTH_DATA_HISTORY` permission, Health Connect lets an app read only
  the 30 days before it was first granted access, for every record type, so a
  long backfill quietly returned about 30 days. The request is its own prompt,
  and the host app declares the permission in its manifest. On iOS there is no
  such limit: the checks report authorized and make no platform call.

### Security
- **Cache encryption replaced.** The previous scheme reused one IV for every
  record written in a process, in AES's CTR mode (labelled `AES-256-CBC`),
  which lets two records be combined to cancel the encryption; the key sat
  in a plain file next to the data; and records had no integrity check.
  Records are now sealed with AES-256-GCM and a fresh 96-bit nonce each, under
  a key kept in the iOS Keychain (after first unlock, this device only) or
  Android secure storage via `flutter_secure_storage`. Tampered records are
  dropped. If the key can't be obtained, the session is not cached rather
  than stored unencrypted. Records, the key file and plaintext leftovers from
  earlier versions are deleted on first use.
- **File names no longer include the device id**, and the plaintext
  `meta.log` is no longer written when encryption is on.

### Fixed
- **`readMetrics()` no longer comes back empty on Android right after
  `initialize()` or another read.** Health Connect reads are spaced 10 s
  apart, and a call inside that gap returned no data. A call for the same
  types and window now gets the previous result, and any other call waits
  out the gap and then reads. Reads run one at a time. On Android,
  `initialize()` now checks the same 30-day window a default `readMetrics()`
  reads, so the first read after it is immediate. Empty reads are no longer
  written to the cache.
- **`getCachedSessions` respects the date range before the limit.** It
  stopped at `limit` records in directory order and then sorted, so it could
  miss the newest sessions. It now filters, sorts newest first, then limits.
- **Two sessions with the same timestamp no longer overwrite each other.**
- **Health Connect data is labelled `health_connect`.** On Android the
  platform adapter reported `source: 'apple_healthkit'` and an `applewatch_`
  device id. The adapter id is unchanged.
- **HRV measures are no longer mixed.** One HRV value was written to both
  `hrv_rmssd` and `hrv_sdnn`, and when a window held both types they were
  averaged together. RMSSD and SDNN are now averaged separately and each
  appears only when the source reported it: HealthKit gives `hrv_sdnn`,
  Health Connect, WHOOP and Garmin give `hrv_rmssd`. Code that read the
  other key now gets `null` instead of a copied value.

## [0.6.2] - 2026-11-04

### Fixed
- `fetchOvernightPhysiology` with `sleepNights` reads HRV and `hrStdBpm`
  from the samples taken asleep only. Both were the whole day's figures, so
  waking activity pulled HRV down and the HR spread up in values that feed
  overnight baselines. A day without a night now has neither. Without
  `sleepNights` the whole-day figures are unchanged.
- iOS sleep reads include "asleep (unspecified)" (`SLEEP_ASLEEP`), how
  HealthKit stores sleep from a source that writes no stages. Those nights
  were invisible on iOS.

## [0.6.1] - 2026-10-30

### Fixed
- `requestPermissions` asks for read access only. It asked for read and
  write on every type, but the SDK never writes; HealthKit refuses to share
  Apple exercise time, so a request with `PermissionType.exercise` failed on
  iOS, and Android hosts were asked for write access they never use.
- `requestPermissions` returns at once when every requested type is
  already granted. Health Connect showed its permission screen on every
  request, so a host that requested before each read showed it every time.
- Android reads Health Connect sleep sessions (`SLEEP_SESSION`). A source
  that writes a session without stages was invisible to every stage type,
  so its nights were missing; the session now gives the night's span, and
  its length when nothing inside it says asleep.
- A night from a source with no sleep stages no longer adds in-bed time to
  asleep time: the total is the asleep minutes, or the in-bed minutes when
  nothing says asleep. Both together gave a night of roughly double length.
  Overlapping asleep, in-bed and session records, such as two apps'
  sessions for one night, count the time they cover once instead of adding
  up. Overlapping sleep stages from two sources are still added.

### Docs
- README: the Android manifest lists read permissions only, adds
  `READ_SLEEP` (sleep reads need it), and iOS no longer needs
  `NSHealthUpdateUsageDescription`.

## [0.6.0] - 2026-10-30

### Added
- `OvernightPhysiologySummary.overnightHrBpm`: the mean HR while asleep, from
  the HR samples inside the night's asleep span. Pass the nights from
  `fetchSleepNights` as `fetchOvernightPhysiology(sleepNights: …)` to get it.
- `SleepNightSummary.sleepStart` / `sleepEnd`: the night's asleep span (the
  in-bed span for a source with no asleep stage).
- Android reads Health Connect's resting heart rate. `PermissionType.heartRate`
  now requests it on both platforms; declare
  `android.permission.health.READ_RESTING_HEART_RATE` to have it granted.
- `HealthAdapter.fetchActiveMinutes`: active minutes per local day — Apple
  exercise time on iOS, Health Connect exercise sessions on Android — split at
  local midnight; a day with no record is absent. Request it with the new
  `PermissionType.exercise`. On Android declare `READ_EXERCISE`,
  `READ_DISTANCE`, `READ_TOTAL_CALORIES_BURNED` and `READ_STEPS`: the plugin
  reads all four for each session, and one missing fails the read. A switch
  over `PermissionType` needs the new case.

### Changed
- **`OvernightPhysiologySummary.restingHrBpm` is only a real resting-HR
  record.** It fell back to the median of the day's HR samples, which on
  Android, with no resting-HR read, was always the case: a daytime figure
  (108 bpm against a sleeping HR in the 50s) reported as resting HR. A day
  without a resting-HR record now has none.
- `fetchSleepNights` groups segments into nights before keying them by wake
  day, so a night that crosses midnight is no longer split across two days,
  and a nap no longer adds to the night's totals: the longest sleep per day
  is the night.

## [0.5.1] - 2026-10-07

### Added
- **BLE: accelerometer stream from Polar chest straps.**
  `connect(enableMotion: true, motionSampleRateHz: 50)` brings up the
  measurement-data service beside the heart-rate service on both platforms;
  `PolarPmdAccel` parses plain and delta-compressed frames into m/s² samples
  and `BleHrmProvider.onMotion` emits the batches. Devices without the service
  are unaffected. On Android the set-up requests a 512-byte MTU first (Polar
  rejects the start command over the default MTU).
- **Garmin: raw real-time stream.** `GarminHealth.rawRealTimeStream` exposes the
  device's real-time data as delivered. `GarminAccelerometerData` now carries
  every sample of a batch with its own timestamp and the sampling rate;
  `x`/`y`/`z`/`timestamp` still mirror the last sample.

### Fixed
- **HealthKit: real-time reads no longer query 30 days of data every tick
  (iOS).** A streaming read (`isRealTime: true`, no explicit range) fell
  through to the 30-day default, so a 1 s heart-rate stream ran one HealthKit
  query per metric type over 30 days plus a 30-minute heartbeat-series query
  every second, and reported the 30-day mean heart rate as the current one.
  Streaming reads now cover the last 2 minutes and run at most every 10 s;
  ticks in between return null, as Android's real-time reads already do.
  Explicit-range reads are unchanged.
- **BLE HRM: request a low-latency connection before subscribing to heart-rate
  notifications (Android).** Straps that report RR intervals notify once per
  beat; on the default connection interval the link falls behind above ~70 bpm
  and the strap drops the beats it cannot send, leaving an RR series that is
  short by 10–40% while the HR value looks normal. Requesting
  `CONNECTION_PRIORITY_HIGH` at subscribe time keeps the link ahead of any human
  heart rate. Applied on both the initial connect and the reconnect path.
- **Garmin: clearer pairing-failure message.** Both platform pairing failure
  codes now map to `GarminPairingError` with actionable guidance instead of a
  raw SDK message; the original error stays on `originalException`.

## [0.5.0] - 2026-07-01

### Added
- **Optional per-request auth-header signer for the cloud providers.** `GarminProvider`,
  `WhoopProvider`, `OuraProvider`, and `FitbitProvider` now accept an optional
  `signRequest` callback (`WearRequestSigner`). When supplied, every backend
  request (OAuth initiate, data fetch, backfill, disconnect) uses the returned
  headers in place of the default app credentials; when omitted, behaviour is
  unchanged. This lets a host app attach device-attested headers to satisfy a
  backend that requires per-request authentication.

## [0.4.6] - 2026-06-25

### Fixed
- **BLE heart-rate handler: two native crash fixes.**
  - Bounds-check the HR Measurement parser (iOS + Android) before reading the
    flags byte, the 16-bit BPM, and each RR interval — a malformed/truncated
    notification no longer traps (Swift) / throws `ArrayIndexOutOfBoundsException`
    (Android).
  - Android scan now answers the result channel at most once: a single-fire
    guard shared between `onScanFailed` and the scan timeout prevents the
    `IllegalStateException: Reply already submitted` crash.

## [0.4.5] - 2026-06-18

### Fixed
- Android: the licensed Garmin `companion-sdk:4.7.0` dependency (and its
  transitive stack — guava, slf4j, logback, SQLCipher, Room) is now wired in
  only when the AAR is actually present at
  `android/repo/.../companion-sdk-4.7.0.aar`. The AAR is gitignored and absent
  from the published package, so previously **any** consumer of the published
  package failed to build with `Could not find com.garmin.health:companion-sdk`.
  Garmin is genuinely optional: without the AAR the OSS bridge stub ships and
  Garmin calls return `UNAVAILABLE`; with it (local dev after `make garmin`, or
  a provisioned CI) the full RTS stack is included. Dart API is unchanged.

## [0.4.4] - 2026-06-18

### Added
- `SleepNightSummary.sleepLatencyMinutes`: sleep onset latency derived from
  stage timing. `HealthAdapter.fetchSleepNights` tracks the in-bed start and
  the first non-awake stage start; latency = first sleep − in-bed, or `null`
  when it can't be derived. Additive and backward-compatible.
- Android: a foreground service keeps generic BLE HRM streaming alive when the
  app is backgrounded, so heart-rate sessions no longer drop on screen-off.

### Fixed
- BLE: auto-reconnect the HR monitor on a mid-session link drop instead of
  ending the session.

## [0.4.3] - 2026-05-26

### Fixed
- iOS: BLE HRM auto-reconnect on cold start no longer fails with
  `DEVICE_NOT_FOUND`. `BleHrmHandler.connect(deviceId:)` used to rely
  on an optional chain over `CBCentralManager`, which is `nil` on the
  first BLE call after a process launch — `retrievePeripherals` and
  `retrieveConnectedPeripherals` then returned nothing and the connect
  short-circuited before the radio came up. The fix mirrors what
  `scan()` already does: lazily instantiate the central manager, and
  if the state is still `.unknown` / `.resetting`, stash the request
  in a new `pendingConnect` slot and finish it from
  `centralManagerDidUpdateState` once `.poweredOn` is reached. On
  `.poweredOff` / `.unauthorized` the pending request is failed with
  the same error codes the scan path already returns. Hosts that
  drive auto-reconnect via `BleHrmService.ensureConnected()` at app
  startup now reconnect to a previously paired strap without a manual
  "Re-scan" tap.

## [0.4.2] - 2026-05-19

### Changed
- Logging hygiene pass across the four wearable adapters (WHOOP, Garmin,
  Fitbit, Oura). Default log level demoted so a live debug run no
  longer drowns the operator in init dumps and full-payload request /
  response logs. Multi-line emoji-prefixed init blocks collapsed to one
  summary line each. Full URIs, full third-party response bodies, and
  user identifiers are no longer logged at INFO level — they're
  DEBUG-only or redacted to suffix-only at INFO. Errors and lifecycle
  events still emit at WARN/ERROR.

### Privacy
- User identifiers and OAuth state nonces are no longer logged in full
  at INFO. Full URIs and full third-party API response bodies are
  DEBUG-only.

## [0.4.1] - 2026-05-08

### Fixed
- iOS: Auto-detect `Frameworks/Companion.xcframework` at `pod install`
  time. When the licensed Garmin Companion XCFramework is present, the
  podspec now wires up `vendored_frameworks` and `-weak_framework
  Companion` automatically (previously this required hand-uncommenting
  two lines, and licensed users hit `Unable to resolve module
  dependency: 'Companion'` if they forgot). OSS consumers without the
  framework continue to get a clean `pod install`; Garmin methods
  surface `GarminSDKError` at runtime as before.

## [0.4.0] - 2026-05-07



The SDK collects normalized wearable signals from the device's platform
health store (Apple HealthKit on iOS, Health Connect on Android) and
from supported third-party vendors (WHOOP, Garmin, Oura, Fitbit) via
their public APIs. Normalization happens in the SDK; HSI generation
happens upstream in `synheart_core`.

### Public surface
- `SynheartWear` facade, `SynheartWearConfig.withAdapters({...})`.
- `DeviceAdapter` enum — `platformHealth`, `whoop`, `garmin`, `oura`,
  `fitbit`. (`platformHealth` covers both Apple HealthKit and Health
  Connect; the legacy name `appleHealthKit` was renamed to make the
  cross-platform behavior obvious.)
- `MetricType` (`hr`, `hrvRmssd`, `hrvSdnn`, `steps`, `calories`,
  `distance`, `stress`), `WearMetrics`, `PermissionType`,
  `ConsentStatus`.
- `RamenEvent` typed event surface with a `DeliveryHint` enum
  (`stream` / `ping` / `unknown`) and `RamenEventDispatcher` that
  materializes a `RamenEvent` into a payload map regardless of
  delivery flavor.
- Garmin Dart layer (platform channel, device manager, SDK adapter,
  error types, all data models — `GarminDevice`,
  `GarminConnectionState`, `GarminRealTimeData`, `GarminWellnessData`,
  `GarminSleepData`, `GarminActivityData`) ships open-source. Only
  the native Kotlin/Swift wrapper that calls Garmin SDK symbols
  requires a Garmin license; without it, Garmin methods surface
  `GarminSDKError`.
- BLE Heart Rate Monitor adapter for direct BLE sensor access.

### Platform support
- iOS 16.0+
- Android API 26+ (Android 8.0+)
- Flutter 3.10.0+

[Unreleased]: https://github.com/synheart-ai/synheart-wear-flutter/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/synheart-ai/synheart-wear-flutter/releases/tag/v0.4.0
[0.3.1]: https://github.com/synheart-ai/synheart-wear-flutter/releases/tag/v0.3.1
