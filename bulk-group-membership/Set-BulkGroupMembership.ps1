<#
.SYNOPSIS
    Adds or removes multiple AD users to/from specified groups in bulk,
    driven by a CSV file.

.DESCRIPTION
    Common onboarding/offboarding tasks (grant VPN access, remove printer
    access, add to a departmental security group) are usually done one
    click at a time in AD Users and Computers. This script processes a CSV
    of Username/GroupName/Action rows and applies every change in one run,
    logging each result and skipping/reporting any user or group that
    doesn't exist rather than failing the whole batch.

.PARAMETER CsvPath
    Path to input CSV. Expected columns: Username,GroupName,Action
    Action must be either "Add" or "Remove".

.EXAMPLE
    .\Set-BulkGroupMembership.ps1 -CsvPath .\sample_data\group_changes.csv

.NOTES
    Author: Harun Saglam
    Requires: ActiveDirectory PowerShell module (RSAT), rights to modify
    the target groups' membership.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string]$CsvPath,

    [string]$LogPath = ".\logs"
)

if (-not (Test-Path $CsvPath)) {
    Write-Error "CSV file not found at path: $CsvPath"
    exit 1
}

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $LogPath "GroupMembershipChanges_$timestamp.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    Add-Content -Path $logFile -Value $line
    Write-Host $line
}

Write-Log "=== Bulk Group Membership update started ==="
Write-Log "Source CSV: $CsvPath"

try {
    Import-Module ActiveDirectory -ErrorAction Stop
    $adModuleAvailable = $true
}
catch {
    Write-Log "ActiveDirectory module not available. Running in DRY-RUN/demo mode." "WARN"
    $adModuleAvailable = $false
}

$changes = Import-Csv -Path $CsvPath
$successCount = 0
$failCount = 0

foreach ($change in $changes) {
    $username  = $change.Username.Trim()
    $groupName = $change.GroupName.Trim()
    $action    = $change.Action.Trim()

    if ($action -notin @("Add", "Remove")) {
        Write-Log "SKIPPED: Invalid action '$action' for $username / $groupName (must be Add or Remove)" "ERROR"
        $failCount++
        continue
    }

    if (-not $adModuleAvailable) {
        Write-Log "[DRY-RUN] Would $action user '$username' $(if ($action -eq 'Add') {'to'} else {'from'}) group '$groupName'" "DRY-RUN"
        $successCount++
        continue
    }

    if ($PSCmdlet.ShouldProcess("$username -> $groupName", $action)) {
        try {
            # Verify user and group both exist before attempting the change
            $null = Get-ADUser -Identity $username -ErrorAction Stop
            $null = Get-ADGroup -Identity $groupName -ErrorAction Stop

            if ($action -eq "Add") {
                Add-ADGroupMember -Identity $groupName -Members $username -ErrorAction Stop
                Write-Log "SUCCESS: Added '$username' to '$groupName'"
            }
            else {
                Remove-ADGroupMember -Identity $groupName -Members $username -Confirm:$false -ErrorAction Stop
                Write-Log "SUCCESS: Removed '$username' from '$groupName'"
            }
            $successCount++
        }
        catch {
            Write-Log "FAILED: $action for '$username' / '$groupName' - $($_.Exception.Message)" "ERROR"
            $failCount++
        }
    }
}

Write-Log "=== Run complete: $successCount succeeded, $failCount failed ==="
Write-Host "`nSummary: $successCount succeeded, $failCount failed. Full log: $logFile"
