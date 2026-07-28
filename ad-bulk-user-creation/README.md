# Bulk AD User Creation

## The Problem
Manually creating new-hire accounts one at a time in Active Directory Users
and Computers is slow and error-prone, especially during batch onboarding
(e.g., a new cohort starting the same week). Each account needs a
standardized username, a temporary password, correct OU placement, and the
"change password at next logon" flag set - easy to miss a step by hand.

## The Solution
`New-BulkADUsers.ps1` takes a CSV of new hires and creates every account in
one run: standardized `firstinitial+lastname` usernames, a randomly
generated compliant temporary password per user, correct OU placement based
on department, and the forced password change flag. Every action (success
or failure) is written to a timestamped log file for audit purposes.

## Usage
```powershell
.\New-BulkADUsers.ps1 -CsvPath .\sample_data\new_hires.csv
```

Add `-WhatIf` to preview changes without creating any accounts:
```powershell
.\New-BulkADUsers.ps1 -CsvPath .\sample_data\new_hires.csv -WhatIf
```

## CSV Format
| FirstName | LastName | Department | JobTitle | OU |
|---|---|---|---|---|
| John | Smith | IT | Help Desk Technician | OU=IT,OU=Employees,DC=corp,DC=local |

See `sample_data/new_hires.csv` for a full example.

## Demo Mode
If the ActiveDirectory PowerShell module isn't available (e.g., no domain
controller present), the script automatically runs in DRY-RUN mode and logs
exactly what it *would* do - useful for demonstrating the logic without a
live AD environment.

## Requirements
- PowerShell 5.1+
- ActiveDirectory module (RSAT) for live execution
- Delegated rights to create users in the target OUs
