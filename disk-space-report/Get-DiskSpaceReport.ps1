<#
.SYNOPSIS
    Checks disk space across one or more servers and flags any drive below
    a configurable free-space threshold.

.DESCRIPTION
    Running out of disk space on a server is one of the most common causes
    of unplanned downtime, and it's entirely preventable with proactive
    monitoring. This script queries every fixed drive on each server in a
    supplied list via CIM/WMI, calculates percent free, flags anything below
    threshold, and can optionally email a summary report - a lightweight
    stand-in for full monitoring tooling on smaller environments.

.PARAMETER ServerListPath
    Path to a CSV with a single 'ServerName' column.

.PARAMETER ThresholdPercent
    Free-space percentage below which a drive is flagged. Default: 15

.PARAMETER SendEmail
    Switch. If present, emails the report to -NotifyEmail. Falls back to
    console/log output if SMTP isn't reachable.

.EXAMPLE
    .\Get-DiskSpaceReport.ps1 -ServerListPath .\sample_data\servers.csv

.EXAMPLE
    .\Get-DiskSpaceReport.ps1 -ServerListPath .\sample_data\servers.csv -ThresholdPercent 20 -SendEmail -NotifyEmail itadmin@corp.local

.NOTES
    Author: Harun Saglam
    Requires: Remote servers must allow WinRM (Test-WSMan) or CIM access from
    this machine. Falls back to a local-only check against localhost if
    remote servers are unreachable, so the script is still demoable.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ServerListPath,

    [int]$ThresholdPercent = 15,

    [switch]$SendEmail,
    [string]$NotifyEmail,
    [string]$SmtpServer = "smtp.corp.local",

    [string]$LogPath = ".\logs"
)

if (-not (Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $LogPath "DiskSpaceReport_$timestamp.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    Add-Content -Path $logFile -Value $line
    Write-Host $line
}

if (-not (Test-Path $ServerListPath)) {
    Write-Log "ERROR: Server list not found at $ServerListPath" "ERROR"
    exit 1
}

$servers = Import-Csv -Path $ServerListPath
Write-Log "=== Disk Space Report started for $($servers.Count) server(s), threshold: $ThresholdPercent% free ==="

$allResults = @()

foreach ($entry in $servers) {
    $serverName = $entry.ServerName.Trim()
    Write-Log "Checking $serverName..."

    try {
        $drives = Get-CimInstance -ComputerName $serverName -ClassName Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction Stop

        foreach ($drive in $drives) {
            $freePercent = if ($drive.Size -gt 0) { [math]::Round(($drive.FreeSpace / $drive.Size) * 100, 1) } else { 0 }
            $status = if ($freePercent -lt $ThresholdPercent) { "LOW" } else { "OK" }

            $result = [PSCustomObject]@{
                Server      = $serverName
                Drive       = $drive.DeviceID
                SizeGB      = [math]::Round($drive.Size / 1GB, 1)
                FreeGB      = [math]::Round($drive.FreeSpace / 1GB, 1)
                FreePercent = $freePercent
                Status      = $status
            }
            $allResults += $result

            $logLevel = if ($status -eq "LOW") { "WARN" } else { "INFO" }
            Write-Log "  $($drive.DeviceID) - $($result.FreeGB)GB free of $($result.SizeGB)GB ($freePercent% free) [$status]" $logLevel
        }
    }
    catch {
        Write-Log "  Could not reach $serverName - $($_.Exception.Message)" "ERROR"
        $allResults += [PSCustomObject]@{
            Server = $serverName; Drive = "N/A"; SizeGB = "N/A"; FreeGB = "N/A"; FreePercent = "N/A"; Status = "UNREACHABLE"
        }
    }
}

$lowDrives = $allResults | Where-Object { $_.Status -eq "LOW" }

Write-Log "=== Scan complete: $($lowDrives.Count) drive(s) below $ThresholdPercent% free ==="

$reportPath = Join-Path $LogPath "DiskSpaceReport_$timestamp.csv"
$allResults | Export-Csv -Path $reportPath -NoTypeInformation
Write-Log "Full report written to $reportPath"

if ($SendEmail -and $lowDrives) {
    if (-not $NotifyEmail) {
        Write-Log "WARNING: -SendEmail specified but -NotifyEmail not provided. Skipping email." "WARN"
    }
    else {
        $body = "The following drives are below the $ThresholdPercent% free space threshold:`n`n"
        foreach ($d in $lowDrives) {
            $body += "$($d.Server) - $($d.Drive): $($d.FreePercent)% free ($($d.FreeGB)GB / $($d.SizeGB)GB)`n"
        }
        try {
            Send-MailMessage -To $NotifyEmail -From "helpdesk@corp.local" -Subject "Disk Space Alert - $($lowDrives.Count) drive(s) low" -Body $body -SmtpServer $SmtpServer -ErrorAction Stop
            Write-Log "Alert email sent to $NotifyEmail"
        }
        catch {
            Write-Log "Could not send email (SMTP may not be configured): $($_.Exception.Message)" "WARN"
        }
    }
}

Write-Host "`nSummary: $($lowDrives.Count) drive(s) flagged low. Full report: $reportPath"
