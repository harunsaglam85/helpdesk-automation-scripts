<#
.SYNOPSIS
    Resets an Active Directory user's password, forces a change at next logon,
    and sends a notification email to the user (or logs it in demo mode).

.DESCRIPTION
    Streamlines the single most common helpdesk ticket type: password resets.
    Given a username, this script verifies the account exists and is enabled,
    generates a compliant temporary password, resets it in AD, forces a change
    at next logon, unlocks the account if it was locked, and sends a
    notification email. Every action is logged with a ticket-style reference ID
    for audit purposes.

.PARAMETER Username
    SamAccountName of the user whose password should be reset.

.PARAMETER TicketId
    Optional helpdesk ticket ID to tag the log entry for traceability.

.PARAMETER NotifyEmail
    Email address to send the temporary password notification to. If omitted,
    the script looks up the user's email attribute in AD.

.EXAMPLE
    .\Reset-ADUserPassword.ps1 -Username jsmith -TicketId "HD-4471"

.NOTES
    Author: Harun Saglam
    Requires: ActiveDirectory PowerShell module (RSAT). SMTP settings must be
    configured for the -NotifyEmail feature to actually send mail; the script
    runs in log-only mode if SMTP is not configured.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string]$Username,

    [string]$TicketId = "N/A",

    [string]$NotifyEmail,

    [string]$SmtpServer = "smtp.corp.local",

    [string]$LogPath = ".\logs"
)

# --- Setup ---------------------------------------------------------------

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $LogPath "PasswordReset_$timestamp.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[{0}] [{1}] [Ticket:{2}] {3}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $TicketId, $Message
    Add-Content -Path $logFile -Value $line
    Write-Host $line
}

function New-TempPassword {
    $upper = -join ((65..90) | Get-Random -Count 2 | ForEach-Object {[char]$_})
    $lower = -join ((97..122) | Get-Random -Count 4 | ForEach-Object {[char]$_})
    $digits = -join ((48..57) | Get-Random -Count 2 | ForEach-Object {[char]$_})
    $special = ('!','@','#','$','%') | Get-Random
    return "$upper$lower$digits$special"
}

Write-Log "=== Password reset requested for user: $Username ==="

# --- Module check (guarded so this is safe to demo without a real domain) ---
try {
    Import-Module ActiveDirectory -ErrorAction Stop
    $adModuleAvailable = $true
}
catch {
    Write-Log "ActiveDirectory module not available. Running in DRY-RUN/demo mode." "WARN"
    $adModuleAvailable = $false
}

if (-not $adModuleAvailable) {
    $tempPassword = New-TempPassword
    Write-Log "[DRY-RUN] Would verify account '$Username', reset password, force change at next logon, and unlock if locked." "DRY-RUN"
    Write-Log "[DRY-RUN] Generated temp password would be: $tempPassword" "DRY-RUN"
    Write-Log "[DRY-RUN] Would notify: $(if ($NotifyEmail) { $NotifyEmail } else { '<looked up from AD email attribute>' })" "DRY-RUN"
    Write-Host "`nDemo mode complete. See $logFile for details."
    exit 0
}

# --- Verify the account exists -------------------------------------------

try {
    $adUser = Get-ADUser -Identity $Username -Properties EmailAddress, LockedOut, Enabled -ErrorAction Stop
}
catch {
    Write-Log "FAILED: No AD account found for username '$Username' - $($_.Exception.Message)" "ERROR"
    exit 1
}

if (-not $adUser.Enabled) {
    Write-Log "WARNING: Account '$Username' is disabled. Password reset will proceed, but flagging for review." "WARN"
}

# --- Reset password --------------------------------------------------------

$tempPassword = New-TempPassword

if ($PSCmdlet.ShouldProcess($Username, "Reset AD Password")) {
    try {
        $securePassword = ConvertTo-SecureString $tempPassword -AsPlainText -Force
        Set-ADAccountPassword -Identity $Username -NewPassword $securePassword -Reset -ErrorAction Stop
        Set-ADUser -Identity $Username -ChangePasswordAtLogon $true -ErrorAction Stop
        Write-Log "SUCCESS: Password reset for '$Username', change-at-next-logon flag set."

        if ($adUser.LockedOut) {
            Unlock-ADAccount -Identity $Username -ErrorAction Stop
            Write-Log "Account '$Username' was locked out - unlocked as part of this reset."
        }
    }
    catch {
        Write-Log "FAILED: Could not reset password for '$Username' - $($_.Exception.Message)" "ERROR"
        exit 1
    }
}

# --- Notification ------------------------------------------------------

$targetEmail = if ($NotifyEmail) { $NotifyEmail } else { $adUser.EmailAddress }

if (-not $targetEmail) {
    Write-Log "WARNING: No email address available for notification. Temp password must be relayed manually: $tempPassword" "WARN"
}
else {
    $subject = "Your password has been reset - Ticket $TicketId"
    $body = @"
Hello,

Your account password has been reset by IT Support.
Temporary password: $tempPassword

You will be required to change this password at your next login.
If you did not request this change, contact the help desk immediately.

Reference Ticket: $TicketId
"@

    try {
        Send-MailMessage -To $targetEmail -From "helpdesk@corp.local" -Subject $subject -Body $body -SmtpServer $SmtpServer -ErrorAction Stop
        Write-Log "Notification email sent to $targetEmail"
    }
    catch {
        Write-Log "Could not send notification email (SMTP may not be configured in this environment). Temp password: $tempPassword" "WARN"
    }
}

Write-Log "=== Password reset workflow complete for '$Username' ==="
Write-Host "`nDone. Full log: $logFile"
