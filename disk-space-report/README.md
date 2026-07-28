# Multi-Server Disk Space Report

## The Problem
A server running out of disk space is one of the most common, entirely
preventable causes of unplanned downtime. Without dedicated monitoring
tooling, checking free space across several servers usually means RDPing
into each one individually.

## The Solution
`Get-DiskSpaceReport.ps1` takes a CSV list of server names, queries every
fixed drive on each via CIM, calculates percent free space, flags any drive
below a configurable threshold, exports a full CSV report, and can
optionally email a summary of only the flagged drives.

## Usage
```powershell
.\Get-DiskSpaceReport.ps1 -ServerListPath .\sample_data\servers.csv
```

With a custom threshold and email alert:
```powershell
.\Get-DiskSpaceReport.ps1 -ServerListPath .\sample_data\servers.csv -ThresholdPercent 20 -SendEmail -NotifyEmail itadmin@corp.local
```

## Server List Format
Single-column CSV:
```
ServerName
DC01
FILESRV01
```
See `sample_data/servers.csv` for the full example. Include `localhost` to
test against the machine running the script.

## Requirements
- PowerShell 5.1+
- WinRM/CIM access to target servers (or run against `localhost` to test
  locally without any remote access configured)
- SMTP server access for email alerts (optional - falls back to log-only)
