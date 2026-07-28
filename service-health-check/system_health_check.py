#!/usr/bin/env python3
"""
system_health_check.py

Cross-platform system health check for helpdesk/sysadmin use: checks disk
space, memory usage, and whether specified critical services/processes are
running. Outputs a clear pass/warn/fail report and exits non-zero on any
failure, so it can be dropped into a cron job or scheduled task and paired
with alerting.

Usage:
    python3 system_health_check.py
    python3 system_health_check.py --disk-threshold 85 --services sshd,cron

Author: Harun Saglam
Note: Uses only the Python standard library (shutil, os) plus optional
psutil for process checks if installed - falls back gracefully if not.
"""

import argparse
import shutil
import sys
import os
from datetime import datetime

try:
    import psutil
    PSUTIL_AVAILABLE = True
except ImportError:
    PSUTIL_AVAILABLE = False


def check_disk_space(path="/", warn_threshold=80, critical_threshold=90):
    total, used, free = shutil.disk_usage(path)
    percent_used = round((used / total) * 100, 1)

    if percent_used >= critical_threshold:
        status = "CRITICAL"
    elif percent_used >= warn_threshold:
        status = "WARNING"
    else:
        status = "OK"

    return {
        "check": f"Disk space ({path})",
        "status": status,
        "detail": f"{percent_used}% used ({used // (1024**3)}GB / {total // (1024**3)}GB)"
    }


def check_memory(warn_threshold=80, critical_threshold=90):
    if not PSUTIL_AVAILABLE:
        return {
            "check": "Memory usage",
            "status": "SKIPPED",
            "detail": "psutil not installed - run 'pip install psutil' to enable this check"
        }

    mem = psutil.virtual_memory()
    percent_used = mem.percent

    if percent_used >= critical_threshold:
        status = "CRITICAL"
    elif percent_used >= warn_threshold:
        status = "WARNING"
    else:
        status = "OK"

    return {
        "check": "Memory usage",
        "status": status,
        "detail": f"{percent_used}% used ({mem.used // (1024**2)}MB / {mem.total // (1024**2)}MB)"
    }


def check_services(service_names):
    results = []

    if not PSUTIL_AVAILABLE:
        for name in service_names:
            results.append({
                "check": f"Service: {name}",
                "status": "SKIPPED",
                "detail": "psutil not installed - cannot verify process list"
            })
        return results

    running_processes = {p.name().lower() for p in psutil.process_iter(['name'])}

    for name in service_names:
        is_running = name.lower() in running_processes
        results.append({
            "check": f"Service: {name}",
            "status": "OK" if is_running else "CRITICAL",
            "detail": "Running" if is_running else "NOT running - service may be down"
        })

    return results


def print_report(results):
    print("=" * 65)
    print("SYSTEM HEALTH CHECK REPORT")
    print(f"Generated: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print("=" * 65)

    has_critical = False
    has_warning = False

    for result in results:
        status = result["status"]
        marker = {
            "OK": "[ OK ]",
            "WARNING": "[WARN]",
            "CRITICAL": "[FAIL]",
            "SKIPPED": "[SKIP]"
        }.get(status, "[????]")

        print(f"{marker} {result['check']:<30} {result['detail']}")

        if status == "CRITICAL":
            has_critical = True
        elif status == "WARNING":
            has_warning = True

    print("=" * 65)

    if has_critical:
        print("Overall status: CRITICAL - one or more checks failed")
    elif has_warning:
        print("Overall status: WARNING - approaching thresholds")
    else:
        print("Overall status: OK")

    return has_critical


def main():
    parser = argparse.ArgumentParser(description="Run a basic system health check.")
    parser.add_argument("--disk-path", default="/", help="Path/drive to check disk usage for (default: /)")
    parser.add_argument("--disk-threshold", type=int, default=80, help="Disk usage %% to warn at (default: 80)")
    parser.add_argument("--services", default="", help="Comma-separated list of process/service names to verify are running")

    args = parser.parse_args()

    results = []
    results.append(check_disk_space(args.disk_path, warn_threshold=args.disk_threshold))
    results.append(check_memory())

    if args.services:
        service_list = [s.strip() for s in args.services.split(",") if s.strip()]
        results.extend(check_services(service_list))

    has_critical = print_report(results)

    sys.exit(1 if has_critical else 0)


if __name__ == "__main__":
    main()
