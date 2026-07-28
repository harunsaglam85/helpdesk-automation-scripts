# Locked-Out Account Checker

## The Problem
Account lockouts are, alongside password resets, one of the highest-volume
helpdesk ticket categories - and users are often unaware they're locked out
until they've already called in frustrated. Proactively catching lockouts
before the ticket comes in is a small but genuinely useful piece of
helpdesk automation.

## The Solution
`Find-LockedOutAccounts.ps1` scans AD (domain-wide or within a specific OU)
for every currently locked-out account and reports who's locked and when.
Unlocking is a separate, explicit opt-in step via `-UnlockAll` - the script
never unlocks automatically, since a lockout can also indicate a genuine
attack attempt worth investigating before restoring access.

## Usage
Report only (safe default):
```powershell
.\Find-LockedOutAccounts.ps1
```

Report and unlock every locked account found:
```powershell
.\Find-LockedOutAccounts.ps1 -UnlockAll
```

Scan a specific OU only:
```powershell
.\Find-LockedOutAccounts.ps1 -SearchBase "OU=Sales,OU=Employees,DC=corp,DC=local"
```

## Demo Mode
Without the ActiveDirectory module available, the script runs in DRY-RUN
mode with simulated locked accounts so the logic can be reviewed without a
live domain.

## Safety Design
Unlocking is strictly opt-in via `-UnlockAll`. The default is report-only -
a human should have the chance to notice a pattern (e.g., the same account
locked out repeatedly overnight) before automatically restoring access.

## Requirements
- PowerShell 5.1+
- ActiveDirectory module (RSAT)
