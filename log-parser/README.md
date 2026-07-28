# Failed Login Analyzer

## The Problem
Auth logs pile up fast, and manually scanning them for brute-force attempts
or suspicious activity isn't scalable. A help desk or junior SOC analyst
needs a fast first-pass triage tool before deciding what to escalate.

## The Solution
`failed_login_analyzer.py` parses SSH auth logs, groups failed login
attempts by source IP, flags any IP that crosses a configurable failure
threshold, and specifically calls out any IP that had failed attempts
*followed by* a successful login - the highest-risk pattern, since it can
indicate a successful brute-force compromise rather than just noisy scanning.

This uses the same detection logic (failure-count thresholds, source-IP
grouping) as the [Splunk SIEM lab](https://github.com/harunsaglam85/Splunk-siem),
implemented here as a standalone, dependency-free Python script that runs
anywhere Python 3 is installed - no SIEM infrastructure required.

## Usage
```bash
python3 failed_login_analyzer.py --log sample_data/auth.log
python3 failed_login_analyzer.py --log sample_data/auth.log --threshold 3 --output report.txt
```

## Sample Output
```
FAILED LOGIN ANALYSIS REPORT
Flagging threshold: 3+ failed attempts from a single IP

Total parsed events: 23
Unique source IPs seen: 8
IPs flagged as suspicious: 3

--- FLAGGED SOURCE IPS (possible brute-force activity) ---

IP: 45.155.205.77
  Failed attempts : 7
  Accepted logins : 0
  Usernames tried  : test
  Time window      : 2026-07-27 11:02:09 to 2026-07-27 11:02:24
```

## Requirements
- Python 3.6+ (standard library only, no external dependencies)

## Possible Extensions
- Add GeoIP lookup to flag foreign-sourced attempts
- Feed flagged IPs directly into a firewall block-list script
- Parse Windows Event Log (Event ID 4625) in addition to SSH logs
