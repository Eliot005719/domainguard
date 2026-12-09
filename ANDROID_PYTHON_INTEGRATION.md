# Flutter–Kotlin–Python Integration

## Configuration

The Android app uses Chaquopy `17.2.0`, which supports the project’s Android Gradle Plugin `8.11.1`. It requires `minSdk 24`, and packages the repository-level `python_engine` directory through the Chaquopy `main` source set. No Python packages or HTTP service are used.

The native bridge is [PythonEngineBridge.kt](android/app/src/main/kotlin/com/example/domainguard/PythonEngineBridge.kt). It starts Python once, imports `python_engine.main`, and retains the active Python `PolicyEngine` object. Flutter maps are round-tripped through the built-in Python `json` module so Python receives actual `dict` and `list` objects required by the existing, validated API.

## Method channel

Channel: `com.example.domainguard/policy_engine`

| Method | Request | Success response |
|---|---|---|
| `initializeEngine` | none | `{pythonStarted, initialized, snapshotLoaded}` |
| `loadPolicySnapshot` | Python policy snapshot object | status object |
| `evaluateEvent` | JSON-compatible event object | Python `PolicyDecision.to_dict()` result |
| `getEngineStatus` | none | status object |

Native errors are reported as MethodChannel errors: `INVALID_ARGUMENT`, `INVALID_SNAPSHOT`, `INVALID_EVENT`, `ENGINE_NOT_READY`, or `ENGINE_FAILURE`. Debug builds log the serialized policy snapshot for diagnosis; release builds do not log policy payloads.

### Example event and response

```json
{"event_type":"DNS_QUERY","subject":"www.youtube.com","source_app":"com.example.domainguard","occurred_at":"2026-12-09T22:30:00Z"}
```

```json
{"decision":"BLOCK","event_type":"DNS_QUERY","subject":"www.youtube.com","reason":"PERMANENT_RESTRICTION","rule_id":"block_youtube","source_app":"com.example.domainguard"}
```

## Atomic replacement

`loadPolicySnapshot` receives a new Python engine from `load_policy_snapshot` before it changes `activeEngine`. If validation fails, the prior engine remains active. Python itself validates schedules, rules, duplicate IDs, and schedule references.

## Developer diagnostics

The Phase 1 engine harness is available at the developer engine route, not on the normal home screen. It remains separate from the product screens.

## Physical-device snapshot diagnostics

Snapshot validation is unchanged. To capture the actual device failure, use a **debug** build because it logs the exact JSON passed through the native serializer; release builds do not log policy payloads.

1. Connect the Android phone with USB debugging enabled and confirm `adb devices` lists it.
2. Install and launch the debug APK on that phone.
3. In PowerShell, clear old logs and begin capture:

   ```powershell
   adb logcat -c
   adb logcat -v threadtime -s DomainGuardBridge:D
   ```

4. Reproduce the failure by opening DomainGuard and performing the same action that triggers the policy snapshot load. Keep the log capture running until `Policy snapshot serialization/loading failed` appears.
5. Stop capture with `Ctrl+C`. Save the relevant `DomainGuardBridge` entries, including the serialized snapshot and Python exception, along with the phone model, Android version, app build, and exact reproduction steps.

The debug log can contain the user's configured domains and keywords. Review and redact personal policy data before sharing it. Do not substitute emulator, mocked, or fabricated device responses for this reproduction.

## Developer engine console

Open Settings and tap the version row seven times to reveal the developer engine console. Use these buttons in order:

1. **Initialize Python Engine**
2. **Load Test Policy**
3. **Test YouTube Domain** — returns `BLOCK (PERMANENT_RESTRICTION)`.
4. **Test Allowed Domain** — returns `ALLOW (NO_MATCHING_RESTRICTION)`.

The screen sends both events across the method channel; neither Flutter nor Kotlin hardcodes the decisions.

## Verification commands

```powershell
py -3 -m unittest discover -s python_engine -p 'test_*.py' -v
cd android
.\gradlew.bat :app:assembleDebug
```

The debug build requires JDK 17 or later. Set `JAVA_HOME` to a JDK 17+ installation before running the Gradle command; this repository includes a Windows Temurin 17 copy under `.tools/temurin17` for local builds. Install the resulting debug APK on either an `arm64-v8a` device or `x86_64` emulator.
