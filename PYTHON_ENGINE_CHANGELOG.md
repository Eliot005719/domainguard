# Python Engine Changelog

## 2026-12-09

- Rebuilt the broken Python policy package using the standard library only.
- Added immutable validated models, including the missing `Schedule` model.
- Implemented hostname/URL/IDN normalization and safe suffix-based domain matching.
- Implemented Unicode-aware keyword modes and timezone-aware, overnight schedules.
- Implemented atomic snapshot/rule/schedule replacement and required precedence.
- Added a JSON-compatible native integration boundary and automated unit tests.
