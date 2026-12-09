"""Hostname-only matching; URLs are accepted solely as input normalization."""
from __future__ import annotations
from urllib.parse import urlsplit
def normalize_hostname(value: str) -> str:
    if not isinstance(value, str): return ""
    candidate = value.strip()
    if not candidate or any(char.isspace() for char in candidate): return ""
    try: host = urlsplit(candidate if "://" in candidate else "//" + candidate).hostname
    except (ValueError, UnicodeError): return ""
    if not host: return ""
    host = host.rstrip(".").casefold()
    if not host or len(host) > 253 or ".." in host or ":" in host: return ""
    try: ascii_host = host.encode("idna").decode("ascii")
    except UnicodeError: return ""
    labels = ascii_host.split(".")
    if any(not label or len(label) > 63 or label[0] == "-" or label[-1] == "-" or not label.replace("-", "").isalnum() for label in labels): return ""
    return ascii_host.lower()
def domain_matches(hostname: str, rule_domain: str) -> bool:
    host, domain = normalize_hostname(hostname), normalize_hostname(rule_domain)
    return bool(host and domain and (host == domain or host.endswith("." + domain)))
