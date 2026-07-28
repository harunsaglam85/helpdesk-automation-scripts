<#
.SYNOPSIS
    Scans Active Directory for currently locked-out user accounts and
    optionally unlocks them.

.DESCRIPTION
    Locked-out accounts are one of the highest-volume helpdesk ticket types
    alongside password resets, and users are often unaware they're locked
    out until they call in frustrated. This script proactively scans for
    every currently locked account domain-wide (or within a specified OU),
    reports who's locked and which domain controller recorded the lockout,
    and can unlock them in bulk with -UnlockAll, logging every action for
    audit purposes.

.PARAMETER SearchBase
    OU to search within. Defaults to the whole domain if omitted.

.PARAMETER UnlockAll
    Switch. If present, unlocks every locked account found. Without this
    switch, the script only reports - it never unlocks by default.

.EXAMPLE
    .\Find-LockedOutAccounts.ps1

.EXAMPLE
    .\Find-LockedOutAccounts.ps1 -UnlockAll

.NOTES
    Author: Harun Saglam
    Requires: ActiveDirectory PowerShell module (RSAT)
    Safety: Unlocking is opt-in via -UnlockAll; the default behavior is
    report-only, since blanket unlocking without investigating *why* an
    account is locked (repeated bad password attempts vs. a potential
    compromise attempt) is a real security consideration worth a human
    decision, not a fully automated one.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$SearchBase,
    [switch]$UnlockAll,
    [string]$LogPath = ".\logs"
)

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $LogPath "LockedOutAccountScan_$timestamp.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    Add-Content -Path $logFile -Value $line
    Write-Host $line
}

Write-Log "=== Locked-Out Account Scan started ==="

try {
    Import-Module ActiveDirectory -ErrorAction Stop
    $adModuleAvailable = $true
}
catch {
    Write-Log "ActiveDirectory module not available. Running in DRY-RUN/demo mode with simulated data." "WARN"
    $adModuleAvailable = $false
}

if (-not $adModuleAvailable) {
    $simulatedLocked = @(
        [PSCustomObject]@{ SamAccountName = "mgarcia"; Name = "Maria Garcia"; LockoutTime = (Get-Date).AddMinutes(-12) }
        [PSCustomObject]@{ SamAccountName = "apatel";  Name = "Aisha Patel";  LockoutTime = (Get-Date).AddMinutes(-45) }
    )
    Write-Log "[DRY-RUN] Simulated scan found $($simulatedLocked.Count) locked account(s):" "DRY-RUN"
    foreach ($acct in $simulatedLocked) {
        Write-Log "[DRY-RUN]   $($acct.SamAccountName) - locked at $($acct.LockoutTime.ToString('yyyy-MM-dd HH:mm:ss'))" "DRY-RUN"
    }
    if ($UnlockAll) {
        Write-Log "[DRY-RUN] Would unlock $($simulatedLocked.Count) account(s)" "DRY-RUN"
    }
    exit 0
}

# --- Live AD query ---------------------------------------------------------

$filterParams = @{
    LockedOut  = $true
    Properties = 'LockedOut', 'AccountLockoutTime'
}
if ($SearchBase) {
    $filterParams['SearchBase'] = $SearchBase
}

try {
    $lockedUsers = Search-ADAccount -LockedOut @(if ($SearchBase) { @{SearchBase=$SearchBase} } else { @{} }) -ErrorAction Stop
}
catch {
    Write-Log "FAILED to query AD for locked accounts: $($_.Exception.Message)" "ERROR"
    exit 1
}

Write-Log "Scan complete: $($lockedUsers.Count) locked-out account(s) found"

foreach ($user in $lockedUsers) {
    Write-Log "LOCKED: $($user.SamAccountName) ($($user.Name))"
}

if ($UnlockAll -and $lockedUsers) {
    foreach ($user in $lockedUsers) {
        if ($PSCmdlet.ShouldProcess($user.SamAccountName, "Unlock account")) {
            try {
                Unlock-ADAccount -Identity $user.SamAccountName -ErrorAction Stop
                Write-Log "SUCCESS: Unlocked '$($user.SamAccountName)'"
            }
            catch {
                Write-Log "FAILED: Could not unlock '$($user.SamAccountName)' - $($_.Exception.Message)" "ERROR"
            }
        }
    }
}
elseif ($lockedUsers) {
    Write-Log "Report-only mode - no accounts were unlocked. Re-run with -UnlockAll to unlock them."
}

Write-Log "=== Locked-Out Account Scan complete ==="
Write-Host "`nSummary: $($lockedUsers.Count) locked-out account(s) found. Full log: $logFile"
