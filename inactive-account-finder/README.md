# Inactive Account Finder

## The Problem
Enabled AD accounts that haven't logged in for months are a real security
exposure - former employees, expired contractor engagements, or forgotten
service accounts sitting active and unmonitored. Finding these manually
means scrolling through AD Users and Computers checking last-logon dates
one at a time.

## The Solution
`Find-InactiveADAccounts.ps1` scans AD for enabled accounts whose last logon
exceeds a configurable threshold (default 90 days), exports a CSV report,
and - only if explicitly requested with `-DisableInactive` - disables the
flagged accounts and moves them to a review OU. It never deletes anything.

## Usage
Report only (default, safe to run anytime):
```powershell
.\Find-InactiveADAccounts.ps1 -DaysInactive 90
```

Report and disable + move to a review OU:
```powershell
.\Find-InactiveADAccounts.ps1 -DaysInactive 120 -DisableInactive -DisabledOU "OU=Disabled Accounts,DC=corp,DC=local"
```

## Demo Mode
Without the ActiveDirectory module available, the script runs in DRY-RUN
mode with simulated sample accounts so the logic and output format can be
reviewed without a live domain.

## Safety Design
Disabling is strictly opt-in via `-DisableInactive`. The default behavior is
report-only - flagging stale accounts for human review rather than taking
automatic action on them.

## Requirements
- PowerShell 5.1+
- ActiveDirectory module (RSAT)
