<#
.SYNOPSIS
    Bulk-creates Active Directory user accounts from a CSV file of new hires.

.DESCRIPTION
    Reads a CSV containing new-hire details (name, department, title, target OU),
    generates a standardized username and a temporary password, creates the AD
    account in the correct OU, sets the user to change password at next logon,
    and logs every action (success or failure) to a timestamped log file.

    Designed to replace the manual, one-by-one new-hire account creation process
    typically done through AD Users and Computers during onboarding.

.PARAMETER CsvPath
    Path to the input CSV. Expected columns: FirstName,LastName,Department,JobTitle,OU

.PARAMETER LogPath
    Directory where the run log will be written. Defaults to .\logs

.EXAMPLE
    .\New-BulkADUsers.ps1 -CsvPath .\sample_data\new_hires.csv

.NOTES
    Author: Harun Saglam
    Requires: ActiveDirectory PowerShell module (RSAT), run with an account that
    has delegated rights to create users in the target OUs.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string]$CsvPath,

    [string]$LogPath = ".\logs"
)

# --- Setup ---------------------------------------------------------------

if (-not (Test-Path $CsvPath)) {
    Write-Error "CSV file not found at path: $CsvPath"
    exit 1
}

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $LogPath "BulkADUserCreation_$timestamp.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    Add-Content -Path $logFile -Value $line
    Write-Host $line
}

Write-Log "=== Bulk AD User Creation started ==="
Write-Log "Source CSV: $CsvPath"

# --- Import module (guarded so the script is safe to demo without a real domain) ---
try {
    Import-Module ActiveDirectory -ErrorAction Stop
    $adModuleAvailable = $true
}
catch {
    Write-Log "ActiveDirectory module not available in this environment. Running in DRY-RUN/demo mode." "WARN"
    $adModuleAvailable = $false
}

# --- Helper: generate a standardized username (first initial + last name, lowercase) ---
function New-Username {
    param([string]$FirstName, [string]$LastName)
    $base = ("{0}{1}" -f $FirstName.Substring(0,1), $LastName) -replace '[^a-zA-Z0-9]', ''
    return $base.ToLower()
}

# --- Helper: generate a temporary password meeting typical complexity requirements ---
function New-TempPassword {
    $upper = -join ((65..90) | Get-Random -Count 2 | ForEach-Object {[char]$_})
    $lower = -join ((97..122) | Get-Random -Count 4 | ForEach-Object {[char]$_})
    $digits = -join ((48..57) | Get-Random -Count 2 | ForEach-Object {[char]$_})
    $special = ('!','@','#','$','%') | Get-Random
    return "$upper$lower$digits$special"
}

# --- Main loop -------------------------------------------------------------

$users = Import-Csv -Path $CsvPath
$successCount = 0
$failCount = 0

foreach ($user in $users) {

    $firstName  = $user.FirstName.Trim()
    $lastName   = $user.LastName.Trim()
    $department = $user.Department.Trim()
    $jobTitle   = $user.JobTitle.Trim()
    $ouPath     = $user.OU.Trim()

    if (-not $firstName -or -not $lastName -or -not $ouPath) {
        Write-Log "Skipping row - missing required field(s): $($user | Out-String)" "ERROR"
        $failCount++
        continue
    }

    $username = New-Username -FirstName $firstName -LastName $lastName
    $tempPassword = New-TempPassword
    $displayName = "$firstName $lastName"
    $upn = "$username@corp.local"

    Write-Log "Processing: $displayName (Username: $username, Dept: $department, OU: $ouPath)"

    if (-not $adModuleAvailable) {
        # Demo/dry-run mode: show exactly what WOULD be executed against a real domain
        Write-Log "[DRY-RUN] Would create AD user '$username' in '$ouPath' with temp password and 'change at next logon' flag set." "DRY-RUN"
        $successCount++
        continue
    }

    if ($PSCmdlet.ShouldProcess($username, "Create AD User")) {
        try {
            $securePassword = ConvertTo-SecureString $tempPassword -AsPlainText -Force

            New-ADUser `
                -Name $displayName `
                -GivenName $firstName `
                -Surname $lastName `
                -SamAccountName $username `
                -UserPrincipalName $upn `
                -Path $ouPath `
                -Department $department `
                -Title $jobTitle `
                -AccountPassword $securePassword `
                -ChangePasswordAtLogon $true `
                -Enabled $true `
                -ErrorAction Stop

            Write-Log "SUCCESS: Created account for $displayName ($username)"
            $successCount++
        }
        catch {
            Write-Log "FAILED: Could not create account for $displayName - $($_.Exception.Message)" "ERROR"
            $failCount++
        }
    }
}

# --- Summary ---------------------------------------------------------------

Write-Log "=== Run complete: $successCount succeeded, $failCount failed ==="
Write-Host "`nSummary: $successCount created, $failCount failed. Full log: $logFile"
