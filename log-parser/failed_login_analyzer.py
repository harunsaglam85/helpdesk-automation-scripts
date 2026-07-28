#!/usr/bin/env python3
"""
failed_login_analyzer.py

Parses SSH/auth logs to identify failed login patterns that may indicate
brute-force attempts, flags source IPs exceeding a configurable failure
threshold, and produces a summary report - the kind of first-pass triage
a help desk or SOC analyst does before escalating to a security team.

This mirrors the detection logic built into the Splunk SIEM lab
(github.com/harunsaglam85/Splunk-siem), but implemented as a standalone,
dependency-free Python tool that can run anywhere Python 3 is available.

Usage:
    python3 failed_login_analyzer.py --log sample_data/auth.log
    python3 failed_login_analyzer.py --log sample_data/auth.log --threshold 3 --output report.txt

Author: Harun Saglam
"""

import argparse
import re
import sys
from collections import defaultdict
from datetime import datetime


# Real-world Ubuntu/Debian auth.log lines come in several shapes depending on
# how far an attempted login got. These patterns cover the three cases this
# tool cares about: an explicit invalid-user attempt, a connection that was
# closed/reset mid-authentication (very common with automated scanners hitting
# "root"), and a genuinely accepted login (password or publickey).

# Example: "Jul 28 15:05:13 hermes-backtester sshd[97120]: Invalid user ubuntu from 195.178.110.30 port 37670"
INVALID_USER_PATTERN = re.compile(
    r"^(?P<timestamp>\w{3}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})\s+\S+\s+"
    r"sshd\[\d+\]:\s+Invalid user\s+(?P<user>\S+)\s+from\s+"
    r"(?P<ip>\d{1,3}(?:\.\d{1,3}){3})\s+port\s+\d+"
)

# Example: "Jul 28 15:03:44 hermes-backtester sshd[97118]: Connection closed by authenticating user root 193.32.162.84 port 34112 [preauth]"
CLOSED_AUTH_PATTERN = re.compile(
    r"^(?P<timestamp>\w{3}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})\s+\S+\s+"
    r"sshd\[\d+\]:\s+Connection (?:closed|reset) by authenticating user\s+"
    r"(?P<user>\S+)\s+(?P<ip>\d{1,3}(?:\.\d{1,3}){3})\s+port\s+\d+"
)

# Example: "Jul 28 15:10:15 hermes-backtester sshd[97211]: Accepted publickey for root from 174.73.54.10 port 57228 ssh2: ..."
ACCEPTED_PATTERN = re.compile(
    r"^(?P<timestamp>\w{3}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})\s+\S+\s+"
    r"sshd\[\d+\]:\s+Accepted\s+(?P<method>password|publickey)\s+for\s+"
    r"(?P<user>\S+)\s+from\s+(?P<ip>\d{1,3}(?:\.\d{1,3}){3})\s+port\s+\d+"
)


def parse_log(log_path):
    """Read the log file and return a list of parsed event dicts.

    Each event dict has: timestamp, user, ip, result ('Failed' or 'Accepted')
    """
    events = []
    unparsed_lines = 0
    sshd_lines_seen = 0

    try:
        with open(log_path, "r") as f:
            for line in f:
                line = line.strip()
                if not line or "sshd" not in line:
                    continue
                sshd_lines_seen += 1

                match = ACCEPTED_PATTERN.match(line)
                if match:
                    data = match.groupdict()
                    data["result"] = "Accepted"
                    events.append(data)
                    continue

                match = INVALID_USER_PATTERN.match(line)
                if match:
                    data = match.groupdict()
                    data["result"] = "Failed"
                    events.append(data)
                    continue

                match = CLOSED_AUTH_PATTERN.match(line)
                if match:
                    data = match.groupdict()
                    data["result"] = "Failed"
                    events.append(data)
                    continue

                unparsed_lines += 1
    except FileNotFoundError:
        print(f"ERROR: Log file not found: {log_path}", file=sys.stderr)
        sys.exit(1)

    if unparsed_lines:
        print(f"Note: {unparsed_lines} sshd line(s) were informational only (e.g. session open/close, pam messages) and were not counted as login attempts.")

    return events


def analyze_events(events, threshold):
    """
    Group events by source IP, count failures/successes, and flag any IP
    whose failed-login count meets or exceeds the threshold.
    """
    ip_stats = defaultdict(lambda: {"failed": 0, "accepted": 0, "users_tried": set(), "timestamps": []})

    for event in events:
        ip = event["ip"]
        ip_stats[ip]["timestamps"].append(event["timestamp"])
        ip_stats[ip]["users_tried"].add(event["user"])
        if event["result"] == "Failed":
            ip_stats[ip]["failed"] += 1
        else:
            ip_stats[ip]["accepted"] += 1

    flagged_ips = {
        ip: stats for ip, stats in ip_stats.items()
        if stats["failed"] >= threshold
    }

    return ip_stats, flagged_ips


def format_report(ip_stats, flagged_ips, threshold, total_events):
    lines = []
    lines.append("=" * 70)
    lines.append("FAILED LOGIN ANALYSIS REPORT")
    lines.append(f"Generated: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    lines.append(f"Flagging threshold: {threshold}+ failed attempts from a single IP")
    lines.append("=" * 70)

    lines.append(f"\nTotal parsed events: {total_events}")
    lines.append(f"Unique source IPs seen: {len(ip_stats)}")
    lines.append(f"IPs flagged as suspicious: {len(flagged_ips)}")

    if flagged_ips:
        lines.append("\n--- FLAGGED SOURCE IPS (possible brute-force activity) ---")
        # Sort by failure count, worst offenders first
        for ip, stats in sorted(flagged_ips.items(), key=lambda x: x[1]["failed"], reverse=True):
            first_seen = min(stats["timestamps"])
            last_seen = max(stats["timestamps"])
            lines.append(f"\nIP: {ip}")
            lines.append(f"  Failed attempts : {stats['failed']}")
            lines.append(f"  Accepted logins : {stats['accepted']}")
            lines.append(f"  Usernames tried  : {', '.join(sorted(stats['users_tried']))}")
            lines.append(f"  Time window      : {first_seen} to {last_seen}")
            if stats["accepted"] > 0:
                lines.append("  ** WARNING: This IP had failed attempts AND a successful login. Investigate immediately. **")
    else:
        lines.append("\nNo IPs met the flagging threshold. No brute-force pattern detected.")

    lines.append("\n--- ALL SOURCE IP SUMMARY ---")
    for ip, stats in sorted(ip_stats.items(), key=lambda x: x[1]["failed"], reverse=True):
        status = "FLAGGED" if ip in flagged_ips else "ok"
        lines.append(f"  {ip:<18} failed={stats['failed']:<4} accepted={stats['accepted']:<4} [{status}]")

    lines.append("\n" + "=" * 70)
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(
        description="Analyze SSH auth logs for failed login / brute-force patterns."
    )
    parser.add_argument("--log", required=True, help="Path to the auth log file to analyze")
    parser.add_argument("--threshold", type=int, default=5,
                         help="Number of failed attempts from one IP to trigger a flag (default: 5)")
    parser.add_argument("--output", help="Optional path to write the report to a file")

    args = parser.parse_args()

    events = parse_log(args.log)
    if not events:
        print("No valid log events found. Nothing to analyze.")
        sys.exit(0)

    ip_stats, flagged_ips = analyze_events(events, args.threshold)
    report = format_report(ip_stats, flagged_ips, args.threshold, len(events))

    print(report)

    if args.output:
        with open(args.output, "w") as f:
            f.write(report)
        print(f"\nReport written to: {args.output}")


if __name__ == "__main__":
    main()
