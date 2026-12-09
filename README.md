# DomainGuard

DomainGuard's Python package is a deterministic, local policy evaluator. Android remains responsible for VPN, DNS, packet, app-launch, and accessibility enforcement.

## Run

Requires Python 3.9+ and the standard library only.

```powershell
py -3 -m unittest discover -s python_engine -p 'test_*.py' -v
py -3 -m py_compile python_engine\models.py python_engine\domain_matcher.py python_engine\keyword_matcher.py python_engine\schedule_evaluator.py python_engine\policy_engine.py python_engine\main.py
```

## Kotlin/Chaquopy contract

Call `load_policy_snapshot(snapshot)` to construct an engine and `evaluate_payload(engine, event)` for evaluation. Both inputs are plain JSON-compatible maps; the result is a JSON-compatible map. Parse and persist Room data on Android, then send a complete validated snapshot to Python atomically.

```json
{"event_type":"DNS_QUERY","subject":"www.youtube.com","source_app":"com.android.chrome","occurred_at":"2026-12-09T22:30:00+05:30"}
```

```json
{"decision":"BLOCK","event_type":"DNS_QUERY","subject":"www.youtube.com","reason":"PERMANENT_RESTRICTION","rule_id":"block_youtube","source_app":"com.android.chrome"}
```

Rules use `DOMAIN`, `KEYWORD`, `APP_NETWORK`, or `APP_LAUNCH`; actions are `BLOCK` or `ALLOW`. Scheduled rules require a schedule ID. Schedule windows use integer weekdays (`0` Monday through `6` Sunday), `HH:MM[:SS]` local times, and an IANA timezone.

Python evaluates only supplied events. It cannot decrypt HTTPS search traffic, enforce DNS/DoH, route per-app VPN traffic, or block an app launch; those capabilities and their Android permission/OS limitations must be implemented natively. DNS rules alone cannot guarantee blocking of DoH, cached DNS, direct-IP, or alternate paths.

## Android integration

Flutter connects to the embedded Python engine through `com.example.domainguard/policy_engine` for website and keyword policy decisions. Application restrictions are handled independently by the native Android application-blocking subsystem through `com.example.domainguard/app_blocking`; they are not included in Python policy snapshots. The engine diagnostic procedure and request/response contract are documented in [ANDROID_PYTHON_INTEGRATION.md](ANDROID_PYTHON_INTEGRATION.md).
