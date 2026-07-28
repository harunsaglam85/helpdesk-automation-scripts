# System Health Check

## The Problem
Catching a full disk, high memory usage, or a crashed critical service
before a user reports it (rather than after) is a basic but high-value
piece of proactive IT operations - the difference between "I noticed the
disk was filling up" and "the server went down and someone had to call it
in."

## The Solution
`system_health_check.py` runs a quick health pass: disk usage against a
configurable warning threshold, memory usage, and whether specified
critical processes/services are actually running. It prints a clear
pass/warn/fail report and exits with a non-zero code on any critical
failure - so it can be dropped straight into a cron job or Windows
Scheduled Task and wired into alerting (email, Slack webhook, etc.).

## Usage
```bash
python3 system_health_check.py
python3 system_health_check.py --disk-threshold 85 --services sshd,nginx
```

## Sample Output
```
SYSTEM HEALTH CHECK REPORT
[ OK ] Disk space (/)                 42.1% used (105GB / 250GB)
[ OK ] Memory usage                   38.2% used (1531MB / 4012MB)
[FAIL] Service: nginx                 NOT running - service may be down
Overall status: CRITICAL - one or more checks failed
```

## Requirements
- Python 3.6+
- `psutil` (optional but recommended): `pip install psutil`
  - Without it, disk checks still work; memory and service checks are
    skipped gracefully rather than erroring out.

## Possible Extensions
- Wire the non-zero exit code into a cron + email/Slack alert
- Add CPU load average as a fourth check
- Package as a Windows Scheduled Task with event log output
