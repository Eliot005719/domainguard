"""Deterministic in-memory policy evaluator. Enforcement belongs to Android."""
from typing import Iterable
from .domain_matcher import domain_matches
from .keyword_matcher import keyword_matches
from .models import EventType, PolicyDecision, PolicyEvent, Rule, RuleType, Schedule, TimingPolicy
from .schedule_evaluator import ScheduleEvaluator
class PolicyEngine:
    def __init__(self, rules: Iterable[Rule] = (), schedules: Iterable[Schedule] = ()) -> None:
        self._rules = (); self._schedules = {}; self.replace_snapshot(rules, schedules)
    @property
    def rules(self): return self._rules
    @property
    def schedules(self): return tuple(self._schedules.values())
    def replace_snapshot(self, rules, schedules) -> None:
        candidate_rules, schedule_values = tuple(rules), tuple(schedules)
        if not all(isinstance(schedule, Schedule) for schedule in schedule_values): raise ValueError("schedules must be Schedule values")
        if len({schedule.id for schedule in schedule_values}) != len(schedule_values): raise ValueError("schedule IDs must be unique")
        candidate_schedules = {schedule.id: schedule for schedule in schedule_values}
        self._validate(candidate_rules, candidate_schedules); self._rules, self._schedules = candidate_rules, candidate_schedules
    def replace_rules(self, rules) -> None: self.replace_snapshot(rules, self._schedules.values())
    def replace_schedules(self, schedules) -> None: self.replace_snapshot(self._rules, schedules)
    @staticmethod
    def _validate(rules, schedules) -> None:
        if not all(isinstance(rule, Rule) for rule in rules): raise ValueError("rules must be Rule values")
        if not all(isinstance(schedule, Schedule) for schedule in schedules.values()): raise ValueError("schedules must be Schedule values")
        if len({r.id for r in rules}) != len(rules): raise ValueError("rule IDs must be unique")
        for rule in rules:
            if rule.timing is TimingPolicy.SCHEDULED and rule.schedule_id not in schedules: raise ValueError(f"rule {rule.id} references a missing schedule")
    def evaluate(self, event: PolicyEvent) -> PolicyDecision:
        if not isinstance(event, PolicyEvent): raise ValueError("event must be a PolicyEvent")
        matched = [rule for rule in self._rules if rule.enabled and self._matches(event, rule) and self._active(rule, event)]
        for timing, reason in ((TimingPolicy.ALWAYS, "PERMANENT_RESTRICTION"), (TimingPolicy.SCHEDULED, "SCHEDULED_RESTRICTION")):
            for rule in matched:
                if rule.timing is timing and rule.action == "BLOCK": return self._result(event, "BLOCK", rule, reason)
        for rule in matched:
            if rule.action == "ALLOW": return self._result(event, "ALLOW", rule, "EXPLICIT_ALLOW_RULE")
        return PolicyDecision("ALLOW", event.event_type, event.subject, "NO_MATCHING_RESTRICTION", source_app=event.source_app)
    def _active(self, rule, event): return rule.timing is TimingPolicy.ALWAYS or ScheduleEvaluator.is_active(self._schedules[rule.schedule_id], event.occurred_at)
    @staticmethod
    def _matches(event, rule):
        if event.event_type in {EventType.DNS_QUERY, EventType.DESTINATION}: return rule.rule_type is RuleType.DOMAIN and domain_matches(event.subject, rule.target)
        if event.event_type is EventType.SEARCH_KEYWORD: return rule.rule_type is RuleType.KEYWORD and keyword_matches(event.subject, rule)
        if event.event_type is EventType.APP_NETWORK: return rule.rule_type is RuleType.APP_NETWORK and event.subject.casefold() == rule.target.casefold()
        if event.event_type is EventType.APP_LAUNCH: return rule.rule_type is RuleType.APP_LAUNCH and event.subject.casefold() == rule.target.casefold()
        return False
    @staticmethod
    def _result(event, decision, rule, reason): return PolicyDecision(decision, event.event_type, event.subject, reason, rule.id, event.source_app)
