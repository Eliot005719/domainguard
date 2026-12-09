"""Unicode-aware matching for text explicitly supplied by the native layer."""
from __future__ import annotations
import re
from .models import Rule, RuleType
def keyword_matches(text: str, rule: Rule) -> bool:
    if not isinstance(text, str) or not isinstance(rule, Rule) or rule.rule_type is not RuleType.KEYWORD: return False
    needle = rule.target.strip()
    if not needle: return False
    haystack = text if rule.case_sensitive else text.casefold(); needle = needle if rule.case_sensitive else needle.casefold()
    if rule.match_type == "EXACT": return haystack.strip() == needle
    if rule.match_type == "CONTAINS": return needle in haystack
    return re.search(r"(?<!\w)" + re.escape(needle) + r"(?!\w)", haystack) is not None
