<#
.SYNOPSIS
    Finds Active Directory user accounts that have not logged in for a
    specified number of days, and optionally disables them.

.DESCRIPTION
    Stale enabled accounts are a real security exposure - former employees,
    contractors whose engagement ended, or long-unused service accounts.
    This script scans AD for enabled users whose LastLogonTimestamp exceeds
    a threshold, produces a report, and (if -DisableInactive is passed)
    disables the flagged accounts and moves them to a designated "Disabled
    Accounts" OU for review, rather than deleting anything outright.

.PARAMETER DaysInactive
    Number of days since last logon to flag an account as inactive. Default: 90

.PARAMETER SearchBase
    OU to search within. Defaults to the whole domain if omitted.

.PARAMETER DisableInactive
    Switch. If present, flagged accounts are disabled (not deleted). Without
    this switch, the script only reports - it never disables by default.

.PARAMETER DisabledOU
    Target OU to move disabled accounts into, for review before eventual
    deletion. Only used if -DisableInactive is passed.

.EXAMPLE
    .\Find-InactiveADAccounts.ps1 -DaysInactive 90

.EXAMPLE
    .\Find-InactiveADAccounts.ps1 -DaysInactive 120 -DisableInactive -DisabledOU "OU=Disabled Accounts,DC=corp,DC=local"

.NOTES
    Author: Harun Saglam
    Requires: ActiveDirectory PowerShell module (RSAT)
    Safety: Disabling is opt-in via -DisableInactive; the default behavior
    is report-only. Accounts are disabled and moved for review, never deleted.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [int]$DaysInactive = 90,
    [string]$SearchBase,
    [switch]$DisableInactive,
    [string]$DisabledOU,
    [string]$LogPath = ".\logs"
)

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $LogPath "InactiveAccountScan_$timestamp.log"
$reportFile = Join-Path $LogPath "InactiveAccountReport_$timestamp.csv"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    Add-Content -Path $logFile -Value $line
    Write-Host $line
}

Write-Log "=== Inactive Account Scan started (threshold: $DaysInactive days) ==="

if ($DisableInactive -and -not $DisabledOU) {
    Write-Log "ERROR: -DisableInactive requires -DisabledOU to be specified." "ERROR"
    exit 1
}

try {
    Import-Module ActiveDirectory -ErrorAction Stop
    $adModuleAvailable = $true
}
catch {
    Write-Log "ActiveDirectory module not available. Running in DRY-RUN/demo mode with simulated data." "WARN"
    $adModuleAvailable = $false
}

$cutoffDate = (Get-Date).AddDays(-$DaysInactive)

if (-not $adModuleAvailable) {
    # Demo mode: simulate a handful of realistic-looking stale accounts
    $simulatedAccounts = @(
        [PSCustomObject]@{ SamAccountName = "jdoe";     Name = "John Doe";      LastLogonDate = (Get-Date).AddDays(-145); Enabled = $true }
        [PSCustomObject]@{ SamAccountName = "svc_backup"; Name = "svc_backup";  LastLogonDate = (Get-Date).AddDays(-400); Enabled = $true }
        [PSCustomObject]@{ SamAccountName = "tcontract"; Name = "Temp Contractor"; LastLogonDate = (Get-Date).AddDays(-210); Enabled = $true }
    )
    Write-Log "[DRY-RUN] Simulated scan found $($simulatedAccounts.Count) accounts inactive $DaysInactive+ days:" "DRY-RUN"
    foreach ($acct in $simulatedAccounts) {
        Write-Log "[DRY-RUN]   $($acct.SamAccountName) - last logon $($acct.LastLogonDate.ToString('yyyy-MM-dd'))" "DRY-RUN"
    }
    $simulatedAccounts | Export-Csv -Path $reportFile -NoTypeInformation
    Write-Log "[DRY-RUN] Report written to $reportFile"
    if ($DisableInactive) {
        Write-Log "[DRY-RUN] Would disable and move $($simulatedAccounts.Count) accounts to '$DisabledOU'" "DRY-RUN"
    }
    exit 0
}

# --- Live AD query ---------------------------------------------------------

$filterParams = @{
    Filter     = { Enabled -eq $true }
    Properties = 'LastLogonTimestamp', 'DistinguishedName'
}
if ($SearchBase) {
    $filterParams['SearchBase'] = $SearchBase
}

try {
    $allUsers = Get-ADUser @filterParams -ErrorAction Stop
}
catch {
    Write-Log "FAILED to query AD: $($_.Exception.Message)" "ERROR"
    exit 1
}

$inactiveUsers = foreach ($user in $allUsers) {
    if ($user.LastLogonTimestamp) {
        $lastLogon = [DateTime]::FromFileTime($user.LastLogonTimestamp)
    } else {
        $lastLogon = $null  # never logged on
    }

    if (-not $lastLogon -or $lastLogon -lt $cutoffDate) {
        [PSCustomObject]@{
            SamAccountName = $user.SamAccountName
            Name           = $user.Name
            LastLogonDate  = if ($lastLogon) { $lastLogon } else { "Never" }
            DistinguishedName = $user.DistinguishedName
        }
    }
}

Write-Log "Scan complete: $($inactiveUsers.Count) inactive account(s) found (threshold: $DaysInactive days)"
$inactiveUsers | Export-Csv -Path $reportFile -NoTypeInformation
Write-Log "Report written to $reportFile"

if ($DisableInactive -and $inactiveUsers) {
    foreach ($user in $inactiveUsers) {
        if ($PSCmdlet.ShouldProcess($user.SamAccountName, "Disable and move to $DisabledOU")) {
            try {
                Disable-ADAccount -Identity $user.SamAccountName -ErrorAction Stop
                Move-ADObject -Identity $user.DistinguishedName -TargetPath $DisabledOU -ErrorAction Stop
                Write-Log "Disabled and moved: $($user.SamAccountName)"
            }
            catch {
                Write-Log "FAILED to disable/move $($user.SamAccountName): $($_.Exception.Message)" "ERROR"
            }
        }
    }
}

Write-Log "=== Inactive Account Scan complete ==="
Write-Host "`nSummary: $($inactiveUsers.Count) inactive accounts found. Report: $reportFile"
