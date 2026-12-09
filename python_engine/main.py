from __future__ import annotations

from datetime import datetime, time
from typing import Any, Mapping

from .models import PolicyEvent, Rule, Schedule, ScheduleWindow
from .policy_engine import PolicyEngine


def _mapping(value: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(value, Mapping):
        raise ValueError(f"{label} must be an object")
    return value


def parse_event(payload: Mapping[str, Any]) -> PolicyEvent:
    """Validate a JSON-compatible event map and return an immutable event."""
    data = _mapping(payload, "event")
    occurred_at = data.get("occurred_at")
    if not isinstance(occurred_at, str):
        raise ValueError("occurred_at must be an ISO-8601 string with offset")
    try:
        instant = datetime.fromisoformat(occurred_at.replace("Z", "+00:00"))
    except ValueError as exc:
        raise ValueError("invalid occurred_at") from exc
    return PolicyEvent(
        data.get("event_type"), data.get("subject"), data.get("source_app"),
        instant, data.get("metadata", {}),
    )


def _window(data: Mapping[str, Any]) -> ScheduleWindow:
    try:
        return ScheduleWindow(
            frozenset(data["weekdays"]), time.fromisoformat(data["start"]),
            time.fromisoformat(data["end"]),
        )
    except (KeyError, TypeError, ValueError) as exc:
        raise ValueError("invalid schedule window") from exc


def load_policy_snapshot(payload: Mapping[str, Any]) -> PolicyEngine:
    """Build a fully validated engine from Room/Kotlin JSON-compatible data."""
    data = _mapping(payload, "snapshot")
    try:
        schedules = [
            Schedule(
                item["id"], item["name"], item["timezone"],
                tuple(_window(_mapping(window, "window")) for window in item["windows"]),
                item.get("enabled", True),
            )
            for item in data.get("schedules", [])
        ]
        rules = [
            Rule(
                item["id"], item["rule_type"], item["target"],
                item.get("action", "BLOCK"), item.get("timing", "ALWAYS"),
                item.get("schedule_id"), item.get("enabled", True),
                item.get("reason", "Matched policy rule"),
                item.get("match_type", "CONTAINS"), item.get("case_sensitive", False),
            )
            for item in data.get("rules", [])
        ]
    except (KeyError, TypeError, ValueError) as exc:
        raise ValueError("invalid policy snapshot") from exc
    return PolicyEngine(rules, schedules)


def evaluate_payload(engine: PolicyEngine, payload: Mapping[str, Any]) -> dict[str, Any]:
    """Evaluate one JSON-compatible event and return a JSON-compatible decision."""
    if not isinstance(engine, PolicyEngine):
        raise ValueError("engine must be a PolicyEngine")
    return engine.evaluate(parse_event(payload)).to_dict()