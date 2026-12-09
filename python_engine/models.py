"""Immutable data contracts for the DomainGuard policy engine."""
from __future__ import annotations
from dataclasses import dataclass, field
from datetime import datetime, time
from enum import Enum
from types import MappingProxyType
from typing import Any, FrozenSet, Mapping, Optional

class EventType(str, Enum):
    DNS_QUERY = "DNS_QUERY"; DESTINATION = "DESTINATION"; SEARCH_KEYWORD = "SEARCH_KEYWORD"; APP_NETWORK = "APP_NETWORK"; APP_LAUNCH = "APP_LAUNCH"
class RuleType(str, Enum):
    DOMAIN = "DOMAIN"; KEYWORD = "KEYWORD"; APP_NETWORK = "APP_NETWORK"; APP_LAUNCH = "APP_LAUNCH"
class TimingPolicy(str, Enum):
    ALWAYS = "ALWAYS"; SCHEDULED = "SCHEDULED"
class Weekday(int, Enum):
    MONDAY = 0; TUESDAY = 1; WEDNESDAY = 2; THURSDAY = 3; FRIDAY = 4; SATURDAY = 5; SUNDAY = 6

def _enum(value: Any, enum_type: type[Enum], name: str) -> Enum:
    try: return value if isinstance(value, enum_type) else enum_type(str(value).upper())
    except (TypeError, ValueError) as exc: raise ValueError(f"invalid {name}") from exc

@dataclass(frozen=True)
class PolicyEvent:
    event_type: EventType
    subject: str
    source_app: Optional[str] = None
    occurred_at: datetime = field(default_factory=lambda: datetime.now().astimezone())
    metadata: Mapping[str, Any] = field(default_factory=dict, repr=False, compare=False)
    def __post_init__(self) -> None:
        object.__setattr__(self, "event_type", _enum(self.event_type, EventType, "event_type"))
        if not isinstance(self.subject, str) or not self.subject.strip(): raise ValueError("subject must be a non-empty string")
        object.__setattr__(self, "subject", self.subject.strip())
        if self.source_app is not None:
            if not isinstance(self.source_app, str) or not self.source_app.strip(): raise ValueError("source_app must be a non-empty string when supplied")
            object.__setattr__(self, "source_app", self.source_app.strip())
        if not isinstance(self.occurred_at, datetime) or self.occurred_at.tzinfo is None or self.occurred_at.utcoffset() is None: raise ValueError("occurred_at must be timezone-aware")
        if not isinstance(self.metadata, Mapping): raise ValueError("metadata must be an object")
        object.__setattr__(self, "metadata", MappingProxyType(dict(self.metadata)))

@dataclass(frozen=True)
class ScheduleWindow:
    weekdays: FrozenSet[Weekday]
    start: time
    end: time
    def __post_init__(self) -> None:
        try:
            if any(isinstance(day, bool) or not isinstance(day, (int, Weekday)) for day in self.weekdays):
                raise ValueError
            days = frozenset(day if isinstance(day, Weekday) else Weekday(day) for day in self.weekdays)
        except (TypeError, ValueError) as exc: raise ValueError("weekdays must contain valid weekday values") from exc
        if not days: raise ValueError("ScheduleWindow must have at least one weekday")
        if not isinstance(self.start, time) or not isinstance(self.end, time): raise ValueError("start and end must be time values")
        if self.start.tzinfo is not None or self.end.tzinfo is not None: raise ValueError("ScheduleWindow times must be local wall-clock times")
        if self.start == self.end: raise ValueError("schedule windows cannot have equal start and end times")
        object.__setattr__(self, "weekdays", days)

@dataclass(frozen=True)
class Schedule:
    id: str; name: str; timezone: str; windows: tuple[ScheduleWindow, ...]; enabled: bool = True
    def __post_init__(self) -> None:
        from datetime import timezone
        from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
        if not isinstance(self.id, str) or not self.id.strip(): raise ValueError("schedule id must be a non-empty string")
        if not isinstance(self.name, str) or not self.name.strip(): raise ValueError("schedule name must be a non-empty string")
        if not isinstance(self.timezone, str) or not self.timezone.strip(): raise ValueError("schedule timezone must be a non-empty IANA timezone")
        try: ZoneInfo(self.timezone)
        except ZoneInfoNotFoundError as exc:
            if self.timezone.strip().upper() != "UTC":
                raise ValueError("invalid IANA timezone") from exc
        windows = tuple(self.windows)
        if not windows or not all(isinstance(window, ScheduleWindow) for window in windows): raise ValueError("schedule must have one or more ScheduleWindow values")
        if not isinstance(self.enabled, bool): raise ValueError("schedule enabled must be a boolean")
        object.__setattr__(self, "id", self.id.strip()); object.__setattr__(self, "name", self.name.strip()); object.__setattr__(self, "timezone", self.timezone.strip()); object.__setattr__(self, "windows", windows)

@dataclass(frozen=True)
class Rule:
    id: str; rule_type: RuleType; target: str; action: str = "BLOCK"; timing: TimingPolicy = TimingPolicy.ALWAYS; schedule_id: Optional[str] = None; enabled: bool = True; reason: str = "Matched policy rule"; match_type: str = "CONTAINS"; case_sensitive: bool = False
    def __post_init__(self) -> None:
        from .domain_matcher import normalize_hostname
        if not isinstance(self.id, str) or not self.id.strip(): raise ValueError("rule id must be a non-empty string")
        object.__setattr__(self, "rule_type", _enum(self.rule_type, RuleType, "rule_type")); object.__setattr__(self, "timing", _enum(self.timing, TimingPolicy, "timing"))
        action = str(self.action).upper()
        if action not in {"BLOCK", "ALLOW"}: raise ValueError("rule action must be BLOCK or ALLOW")
        if not isinstance(self.target, str) or not self.target.strip(): raise ValueError("rule target must be a non-empty string")
        match_type = str(self.match_type).upper()
        if match_type not in {"EXACT", "CONTAINS", "WORD"}: raise ValueError("match_type must be EXACT, CONTAINS, or WORD")
        if self.timing is TimingPolicy.SCHEDULED and (not isinstance(self.schedule_id, str) or not self.schedule_id.strip()): raise ValueError("scheduled rules require schedule_id")
        if self.timing is TimingPolicy.ALWAYS and self.schedule_id is not None: raise ValueError("always rules must not reference a schedule")
        if self.rule_type is RuleType.DOMAIN and not normalize_hostname(self.target): raise ValueError("domain rule target must be a valid hostname")
        if not isinstance(self.enabled, bool) or not isinstance(self.case_sensitive, bool): raise ValueError("rule boolean fields must be booleans")
        object.__setattr__(self, "id", self.id.strip()); object.__setattr__(self, "target", self.target.strip()); object.__setattr__(self, "action", action); object.__setattr__(self, "match_type", match_type); object.__setattr__(self, "schedule_id", self.schedule_id.strip() if self.schedule_id else None); object.__setattr__(self, "reason", self.reason.strip() if isinstance(self.reason, str) and self.reason.strip() else "Matched policy rule")

@dataclass(frozen=True)
class PolicyDecision:
    decision: str; event_type: EventType; subject: str; reason: str; rule_id: Optional[str] = None; source_app: Optional[str] = None
    def __post_init__(self) -> None:
        decision = str(self.decision).upper()
        if decision not in {"BLOCK", "ALLOW"}: raise ValueError("decision must be BLOCK or ALLOW")
        object.__setattr__(self, "decision", decision); object.__setattr__(self, "event_type", _enum(self.event_type, EventType, "event_type"))
    def to_dict(self) -> dict[str, Optional[str]]:
        return {"decision": self.decision, "event_type": self.event_type.value, "subject": self.subject, "reason": self.reason, "rule_id": self.rule_id, "source_app": self.source_app}
