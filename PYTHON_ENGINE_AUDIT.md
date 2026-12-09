# Python Engine Audit

Audit performed 2026-12-09. The Flutter and Kotlin shell was inspected but not modified; it contains only the stock `MainActivity` and no Python/Chaquopy integration yet.

| File inspected | Severity | Problem and cause | Correction |
|---|---:|---|---|
| `models.py` | Critical | Post-init validation was outside classes, timestamps were misspelled, Schedule was missing, and the decision type was wrong. | Replaced with immutable validated models and `Schedule`. |
| `domain_matcher.py` | Critical | Normalization could return `None`, mishandled ports, and accepted malformed hosts. | Added URL/port/trailing-dot/IDN normalization and label validation. |
| `keyword_matcher.py` | Medium | Invalid rule validation made matching unreliable. | Centralized validation and preserved Unicode-aware match modes. |
| `schedule_evaluator.py` | Critical | Undefined exception variable and absent Schedule model prevented evaluation. | Added validated timezone conversion and overnight attribution. |
| `policy_engine.py` | Critical | Invalid imports/syntax/indentation, undefined symbols, wrong predicates, and broken precedence. | Reimplemented matching, atomic updates, validation, and required precedence. |
| `__init__.py` | High | `_all_` was misspelled and exports were incomplete. | Added stable public API exports. |
| `main.py` | High | Empty; native JSON contract did not exist. | Added event/snapshot parsing and JSON-ready decisions. |
| `test_policy_engine.py` | Critical | Syntax-invalid tests could not run. | Replaced with runnable behavior and integration coverage. |
| Android Gradle and `MainActivity.kt` | Medium | No Chaquopy bridge or native enforcement exists. | Documented integration requirements; Kotlin was not changed. |

No external Python dependencies are required. Remaining limitations are native-platform constraints documented in `README.md`.
