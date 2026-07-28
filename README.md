# Helpdesk Automation Scripts

A collection of standalone PowerShell and Python scripts that automate the
most common, repetitive tasks a help desk or junior sysadmin handles daily:
new-hire account creation, password resets, security log triage, and basic
system health monitoring.

Each script solves one real, specific problem, includes sample data so it
can be run and demonstrated without a live production environment, and logs
every action for audit traceability.

## Scripts

| Script | Language | Problem It Solves |
|---|---|---|
| [`ad-bulk-user-creation`](./ad-bulk-user-creation) | PowerShell | Bulk-create AD accounts from a CSV of new hires instead of one-by-one manual entry |
| [`password-reset-tool`](./password-reset-tool) | PowerShell | Automates the full password reset workflow: reset, unlock, force change, notify |
| [`inactive-account-finder`](./inactive-account-finder) | PowerShell | Finds enabled AD accounts inactive 90+ days; optionally disables and quarantines them for review |
| [`bulk-group-membership`](./bulk-group-membership) | PowerShell | Adds/removes users to/from AD groups in bulk from a CSV (VPN access, printer access, etc.) |
| [`locked-out-account-checker`](./locked-out-account-checker) | PowerShell | Proactively finds locked-out accounts before the helpdesk ticket comes in; optional bulk unlock |
| [`disk-space-report`](./disk-space-report) | PowerShell | Checks disk space across multiple servers via CIM, flags low-space drives, optional email alert |
| [`log-parser`](./log-parser) | Python | Detects brute-force login patterns in auth logs and flags suspicious source IPs |
| [`service-health-check`](./service-health-check) | Python | Monitors disk, memory, and critical service status; exits non-zero for alerting integration |

## Real-World Testing

Two of these tools have been run against genuinely live systems, not just
sample data:

- **`service-health-check`** was run against a live production server (a
  24/7 Hetzner-hosted algorithmic trading system) and correctly reported
  real disk/memory usage and confirmed the actual systemd trading services
  were active.
- **`log-parser`** was run against a real production server's live
  `auth.log`, correctly parsing 224 real SSH authentication events and
  flagging 13 genuine brute-force source IPs out of 31 unique IPs seen -
  including correctly identifying that none of the flagged attacking IPs
  had a successful login, versus two legitimate IPs that did.

## Design Principles

- **Runnable without a live domain/environment.** The PowerShell scripts
  detect whether the ActiveDirectory module is available and fall back to a
  DRY-RUN mode that logs exactly what would happen - so the logic can be
  demonstrated and reviewed without a production Active Directory.
- **Every action is logged.** Timestamped logs with ticket-reference support
  where relevant, because helpdesk work needs an audit trail.
- **Sample data included.** Every script ships with realistic sample input
  in its `sample_data/` folder so it can be run immediately.

## Related Projects
- [`spy-0dte-trader`](https://github.com/harunsaglam85/spy-0dte-trader) -
  production 24/7 Python system (systemd, cron, REST APIs, SQLite)
- [`Splunk-siem`](https://github.com/harunsaglam85/Splunk-siem) - SIEM lab
  the log-parser detection logic is derived from
- [`active-directory-home-lab`](https://github.com/harunsaglam85/active-directory-home-lab) -
  the AD environment these scripts are designed to operate against

## Author
Harun Saglam - [LinkedIn](https://linkedin.com/in/harun-saglam-362287264) | [GitHub](https://github.com/harunsaglam85)
