#!/usr/bin/env python3
"""Configure Suricata IPS on OPNsense ${opnsense_version} via the management REST API."""
import base64
import json
import ssl
import sys
import time
import urllib.error
import urllib.request

API_USER = """${api_user}"""
API_PASS = """${api_password}"""
IPS_MODE = "${ips_mode}"   # "1" = IPS inline-blocking, "0" = IDS detection-only

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

_auth = base64.b64encode(f"{API_USER}:{API_PASS}".encode()).decode()
_base = "https://127.0.0.1/api"


def call(path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        _base + path,
        data=data,
        headers={"Authorization": "Basic " + _auth, "Content-Type": "application/json"},
    )
    try:
        resp = urllib.request.urlopen(req, context=ctx, timeout=60)
        return json.loads(resp.read())
    except urllib.error.HTTPError as exc:
        print(f"  HTTP {exc.code} on {path}: {exc.read().decode()}", file=sys.stderr)
        return {}
    except Exception as exc:
        print(f"  Error on {path}: {exc}", file=sys.stderr)
        return {}


# ── Step 1: Wait for the OPNsense API ──────────────────────────────────────
print("[1/5] Waiting for OPNsense API (up to 5 minutes)...")
for attempt in range(30):
    if call("/core/firmware/info"):
        print(f"      API ready after {attempt * 10}s.")
        break
    time.sleep(10)
else:
    print("      WARNING: API still not responding — proceeding anyway.", file=sys.stderr)

# ── Step 2: Configure general IDS/IPS settings ─────────────────────────────
mode_label = "IPS (inline blocking)" if IPS_MODE == "1" else "IDS (detection only)"
print(f"[2/5] Enabling Suricata in {mode_label} mode on WAN interface...")
result = call("/ids/settings/setSettings", {
    "ids": {
        "general": {
            "enabled":       "1",
            "ips":           IPS_MODE,
            "interfaces":    "wan",
            "rotation":      "weekly",
            "syslog_alerts": "1",
            "syslog_output": "1",
            "log_payload":   "0",
            "verbosity":     "",
        }
    }
})
print(f"      {result}")

# ── Step 3: Enable ET Open (Emerging Threats) ruleset ──────────────────────
print("[3/5] Enabling ET Open ruleset...")
rulesets = call("/ids/settings/listRulesets")
enabled = 0
for r in rulesets.get("rows", []):
    fname = r.get("filename", "").lower()
    desc  = r.get("description", "").lower()
    if "et-open" in fname or "emerging" in fname or "et open" in desc:
        call(f"/ids/settings/toggleRuleset/{r['uuid']}", {"enabled": "1"})
        print(f"      Enabled: {r.get('description', r['uuid'])}")
        enabled += 1

if enabled == 0:
    print("      WARNING: No ET Open rulesets found via listRulesets.")
    print("      Enable manually: OPNsense UI → Services → Intrusion Detection → Download tab")

# ── Step 4: Download / update rulesets ─────────────────────────────────────
print("[4/5] Downloading rulesets (may take a few minutes)...")
result = call("/ids/settings/downloadRulesets")
print(f"      {result}")

# ── Step 5: Apply configuration and start service ──────────────────────────
print("[5/5] Applying configuration and starting Suricata...")
call("/ids/service/reconfigure")
call("/ids/service/start")
print("      Done.")

print("\nSuricata IPS configuration complete.")
print(f"Mode : {mode_label}")
print("Logs : syslog → log forwarder VM → Microsoft Sentinel (Syslog table)")
print("UI   : https://<opnsense-public-ip> → Services → Intrusion Detection → Alerts")
