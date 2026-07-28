# Automated Password Reset Tool

## The Problem
Password resets are the single most common helpdesk ticket type. The manual
process - look up the user, verify identity, reset in AD, check if locked
out, unlock if needed, generate a temp password, relay it securely, force a
change at next logon - is repetitive and easy to do inconsistently across
different technicians.

## The Solution
`Reset-ADUserPassword.ps1` runs the entire reset workflow from a single
command: verifies the account exists, generates a compliant temporary
password, resets it, forces a change at next logon, automatically unlocks
the account if it was locked out, and sends (or logs) a notification email.
Every action is tagged with an optional helpdesk ticket ID for audit
traceability.

## Usage
```powershell
.\Reset-ADUserPassword.ps1 -Username jsmith -TicketId "HD-4471"
```

Specify a notification address explicitly instead of using the AD email
attribute:
```powershell
.\Reset-ADUserPassword.ps1 -Username jsmith -TicketId "HD-4471" -NotifyEmail jsmith@corp.local
```

## Demo Mode
If the ActiveDirectory module isn't available, the script runs in DRY-RUN
mode: it generates a sample temporary password and logs exactly what
actions it would take against a real domain, without requiring a live AD
environment to demonstrate the logic.

## Why This Matters
This script demonstrates the same workflow a help desk technician performs
dozens of times a week - just made consistent, logged, and auditable
instead of manual and undocumented.

## Requirements
- PowerShell 5.1+
- ActiveDirectory module (RSAT) for live execution
- SMTP server access for live email notifications (optional - falls back
  to logging the temp password if SMTP isn't configured)
