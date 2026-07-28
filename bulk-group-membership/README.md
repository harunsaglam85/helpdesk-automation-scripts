# Bulk Group Membership Manager

## The Problem
Onboarding and role changes routinely require adding or removing users from
multiple AD security groups (VPN access, shared drive access, printer
groups, departmental groups). Doing this one group/one user at a time in
AD Users and Computers doesn't scale for batch changes like a new cohort
starting the same week.

## The Solution
`Set-BulkGroupMembership.ps1` reads a CSV of Username/GroupName/Action rows
and applies every membership change in a single run. It verifies both the
user and group exist before attempting each change, so one bad row doesn't
silently fail the rest of the batch, and logs every success/failure for
audit purposes.

## Usage
```powershell
.\Set-BulkGroupMembership.ps1 -CsvPath .\sample_data\group_changes.csv
```

## CSV Format
| Username | GroupName | Action |
|---|---|---|
| jsmith | VPN-Access | Add |
| apatel | VPN-Access | Remove |

`Action` must be exactly `Add` or `Remove`. See
`sample_data/group_changes.csv` for a full example.

## Demo Mode
Without the ActiveDirectory module available, the script runs in DRY-RUN
mode and logs exactly what group changes it would make for each row.

## Requirements
- PowerShell 5.1+
- ActiveDirectory module (RSAT)
- Rights to modify membership of the target groups
