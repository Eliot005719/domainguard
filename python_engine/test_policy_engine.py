import unittest
from datetime import datetime, time
from zoneinfo import ZoneInfo
from python_engine import EventType, PolicyDecision, PolicyEngine, PolicyEvent, Rule, RuleType, Schedule, ScheduleWindow, TimingPolicy, Weekday, evaluate_payload, load_policy_snapshot, parse_event
from python_engine.domain_matcher import domain_matches, normalize_hostname
from python_engine.keyword_matcher import keyword_matches
KOLKATA = ZoneInfo("Asia/Kolkata")
def event(kind, subject, hour=23): return PolicyEvent(kind, subject, "com.android.chrome", datetime(2026, 12, 7, hour, tzinfo=KOLKATA))
def night(enabled=True): return Schedule("night", "Night", "Asia/Kolkata", (ScheduleWindow(frozenset(Weekday), time(22), time(6)),), enabled)
class DomainTests(unittest.TestCase):
    def test_root_subdomain_trailing_url_and_idn(self):
        self.assertTrue(domain_matches("youtube.com", "youtube.com")); self.assertTrue(domain_matches("www.youtube.com.", "youtube.com")); self.assertTrue(domain_matches("https://m.youtube.com:443/path", "youtube.com")); self.assertTrue(domain_matches("bücher.example", "xn--bcher-kva.example"))
    def test_lookalikes_and_invalid_are_not_matches(self):
        self.assertFalse(domain_matches("notyoutube.com", "youtube.com")); self.assertFalse(domain_matches("youtube.com.example.org", "youtube.com")); self.assertEqual(normalize_hostname("bad host"), "")
class KeywordTests(unittest.TestCase):
    def test_modes_casefold_special_and_false_positive(self):
        exact = Rule("exact", RuleType.KEYWORD, "Café", match_type="EXACT"); contains = Rule("contains", RuleType.KEYWORD, "c++", match_type="CONTAINS"); word = Rule("word", RuleType.KEYWORD, "insta", match_type="WORD")
        self.assertTrue(keyword_matches(" café ", exact)); self.assertTrue(keyword_matches("learn C++ today", contains)); self.assertTrue(keyword_matches("open insta now", word)); self.assertFalse(keyword_matches("instagram", word)); self.assertFalse(keyword_matches("", word))
class ScheduleTests(unittest.TestCase):
    def test_normal_boundaries_and_disabled(self):
        schedule = Schedule("work", "Work", "Asia/Kolkata", (ScheduleWindow(frozenset({Weekday.MONDAY}), time(9), time(17)),))
        from python_engine.schedule_evaluator import ScheduleEvaluator
        self.assertTrue(ScheduleEvaluator.is_active(schedule, datetime(2026, 12, 7, 9, tzinfo=KOLKATA))); self.assertFalse(ScheduleEvaluator.is_active(schedule, datetime(2026, 12, 7, 17, tzinfo=KOLKATA))); self.assertFalse(ScheduleEvaluator.is_active(night(False), event(EventType.DNS_QUERY, "x").occurred_at))
    def test_overnight_attribution_and_timezone_conversion(self):
        from python_engine.schedule_evaluator import ScheduleEvaluator
        monday = Schedule("m", "Monday", "Asia/Kolkata", (ScheduleWindow(frozenset({Weekday.MONDAY}), time(22), time(6)),))
        self.assertTrue(ScheduleEvaluator.is_active(monday, datetime(2026, 12, 8, 1, tzinfo=KOLKATA))); self.assertFalse(ScheduleEvaluator.is_active(monday, datetime(2026, 12, 8, 6, tzinfo=KOLKATA))); self.assertTrue(ScheduleEvaluator.is_active(monday, datetime(2026, 12, 7, 17, 30, tzinfo=ZoneInfo("UTC"))))
class EngineTests(unittest.TestCase):
    def test_precedence_and_expiry(self):
        engine = PolicyEngine([Rule("allow", RuleType.DOMAIN, "youtube.com", action="ALLOW"), Rule("block", RuleType.DOMAIN, "youtube.com"), Rule("scheduled", RuleType.DOMAIN, "example.com", timing=TimingPolicy.SCHEDULED, schedule_id="night")], [night()])
        self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "www.youtube.com")).rule_id, "block"); self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "example.com", 23)).decision, "BLOCK"); self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "example.com", 12)).decision, "ALLOW")
    def test_app_event_types_disabled_and_validation(self):
        engine = PolicyEngine([Rule("network", RuleType.APP_NETWORK, "com.video"), Rule("launch", RuleType.APP_LAUNCH, "com.game"), Rule("off", RuleType.DOMAIN, "off.example", enabled=False)])
        self.assertEqual(engine.evaluate(event(EventType.APP_NETWORK, "COM.VIDEO")).decision, "BLOCK"); self.assertEqual(engine.evaluate(event(EventType.APP_LAUNCH, "com.game")).decision, "BLOCK"); self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "off.example")).decision, "ALLOW")
        with self.assertRaises(ValueError): PolicyEngine([Rule("same", RuleType.DOMAIN, "a.com"), Rule("same", RuleType.DOMAIN, "b.com")])
        with self.assertRaises(ValueError): PolicyEngine([Rule("missing", RuleType.DOMAIN, "a.com", timing="SCHEDULED", schedule_id="none")])
        with self.assertRaises(ValueError): PolicyEvent("UNKNOWN", "x", occurred_at=datetime(2026, 1, 1, tzinfo=KOLKATA))
    def test_replacements_are_atomic(self):
        engine = PolicyEngine([Rule("kept", RuleType.DOMAIN, "kept.example")])
        with self.assertRaises(ValueError): engine.replace_rules([Rule("bad", RuleType.DOMAIN, "x.example", timing="SCHEDULED", schedule_id="missing")])
        self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "kept.example")).decision, "BLOCK")
        scheduled = PolicyEngine([Rule("timed", RuleType.DOMAIN, "x.example", timing="SCHEDULED", schedule_id="night")], [night()])
        with self.assertRaises(ValueError): scheduled.replace_schedules([])
        self.assertEqual(scheduled.evaluate(event(EventType.DNS_QUERY, "x.example")).decision, "BLOCK")
    def test_json_contract_snapshot_replacement_and_invalid_input(self):
        engine = load_policy_snapshot({"schedules": [], "rules": [{"id":"youtube", "rule_type":"DOMAIN", "target":"youtube.com"}]})
        output = evaluate_payload(engine, {"event_type":"DNS_QUERY", "subject":"www.youtube.com", "source_app":"com.android.chrome", "occurred_at":"2026-12-09T22:30:00+05:30"})
        self.assertEqual(output, {"decision":"BLOCK", "event_type":"DNS_QUERY", "subject":"www.youtube.com", "reason":"PERMANENT_RESTRICTION", "rule_id":"youtube", "source_app":"com.android.chrome"})
        engine.replace_rules([Rule("other", RuleType.DOMAIN, "other.example")]); self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "youtube.com")).decision, "ALLOW")
        with self.assertRaises(ValueError): evaluate_payload(engine, {"event_type":"DNS_QUERY", "subject":"x", "occurred_at":"not-a-date"})

class IntegrationBoundaryTests(unittest.TestCase):
    def test_string_enums_and_weekday_json_integers(self):
        rule = Rule("r", "DOMAIN", "example.com", timing="always")
        self.assertIs(rule.rule_type, RuleType.DOMAIN); self.assertIs(rule.timing, TimingPolicy.ALWAYS)
        self.assertIs(PolicyEvent("dns_query", "example.com", occurred_at=datetime(2026, 1, 1, tzinfo=KOLKATA)).event_type, EventType.DNS_QUERY)
        window = ScheduleWindow(frozenset({0, 6}), time(9), time(10))
        self.assertEqual(window.weekdays, frozenset({Weekday.MONDAY, Weekday.SUNDAY}))
        for invalid in ({"0"}, {0.0}, {True}, {7}):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError): ScheduleWindow(frozenset(invalid), time(9), time(10))
    def test_timestamp_offsets_z_and_naive_rejection(self):
        self.assertEqual(parse_event({"event_type":"DNS_QUERY", "subject":"x.example", "occurred_at":"2026-12-09T17:00:00Z"}).occurred_at.utcoffset().total_seconds(), 0)
        self.assertEqual(parse_event({"event_type":"DNS_QUERY", "subject":"x.example", "occurred_at":"2026-12-09T22:30:00+05:30"}).occurred_at.utcoffset().total_seconds(), 19800)
        with self.assertRaises(ValueError): parse_event({"event_type":"DNS_QUERY", "subject":"x.example", "occurred_at":"2026-12-09T22:30:00"})
    def test_tuple_windows_malformed_inputs_and_metadata(self):
        schedule = Schedule("tuple", "Tuple", "Asia/Kolkata", (ScheduleWindow(frozenset({0}), time(9), time(10)),))
        self.assertEqual(len(schedule.windows), 1)
        for payload in ([], {"rules": "not-a-list"}, {"schedules": [{"id":"x"}], "rules": []}):
            with self.subTest(payload=payload), self.assertRaises(ValueError): load_policy_snapshot(payload)
        with self.assertRaises(ValueError): parse_event({"event_type":"DNS_QUERY", "subject":"x", "occurred_at":"2026-01-01T00:00:00Z", "metadata": []})
        with self.assertRaises(ValueError): parse_event({"event_type":"UNKNOWN", "subject":"x", "occurred_at":"2026-01-01T00:00:00Z"})
    def test_serialization_and_atomic_snapshot_failure(self):
        decision = PolicyDecision("allow", "DNS_QUERY", "x.example", "test", source_app="com.example")
        self.assertEqual(decision.to_dict(), {"decision":"ALLOW", "event_type":"DNS_QUERY", "subject":"x.example", "reason":"test", "rule_id":None, "source_app":"com.example"})
        engine = PolicyEngine([Rule("kept", "DOMAIN", "kept.example")])
        with self.assertRaises(ValueError): engine.replace_snapshot([Rule("new", "DOMAIN", "new.example")], [object()])
        self.assertEqual(engine.evaluate(event(EventType.DNS_QUERY, "kept.example")).decision, "BLOCK")
if __name__ == "__main__": unittest.main()
