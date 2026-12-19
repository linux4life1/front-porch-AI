# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Exercise the production pipe watcher on each native CI platform."""

import os
from pathlib import Path
import subprocess
import sys

binary = Path(sys.argv[1]) / ("voice-lifetime-smoke.exe" if os.name == "nt" else "voice-lifetime-smoke")


def ready(process):
    message, threads = process.stdout.readline().split()
    assert message == b"ready" and 1 <= int(threads) <= 12
    assert process.poll() is None
    return int(threads)


if len(sys.argv) > 2:
    # The smoke process inherits stdout. EOF on the outer reader therefore
    # requires both the parent and the 15-second mock workload to exit.
    with subprocess.Popen([binary], stdin=subprocess.PIPE, stdout=sys.stdout) as worker:
        sys.exit(worker.wait())


def check_pipe():
    with subprocess.Popen([binary], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as helper:
        try:
            threads = ready(helper)
            helper.stdin.close()
            assert helper.wait(timeout=3) == 3
            print("Pipe close stopped the worker. CPU budget", threads)
            return threads
        finally:
            if helper.poll() is None:
                helper.kill()


check_pipe()
if sys.platform.startswith("linux"):
    # The worker inherits the launcher's affinity. Narrow the actual mask so
    # a fixed count or machine-wide CPU query cannot pass the smoke test.
    allowed = os.sched_getaffinity(0)
    try:
        for count in (1, 2, 3, 4, 7, 8, 12, 16, 24):
            if count > len(allowed):
                break
            os.sched_setaffinity(0, sorted(allowed)[:count])
            threads = check_pipe()
            expected = max(1, min(12, count * 3 // 4))
            assert threads == expected, (count, expected, threads)
            print(f"{count} logical CPUs visible, {threads} worker threads")
    finally:
        os.sched_setaffinity(0, allowed)

for method in ("terminate", "kill"):
    with subprocess.Popen([sys.executable, __file__, sys.argv[1], "parent"], stdout=subprocess.PIPE) as parent:
        try:
            ready(parent)
            getattr(parent, method)()
            # communicate waits for inherited stdout to close on Unix and Windows.
            parent.communicate(timeout=3)
            assert parent.returncode != 0
            print("Worker exited after parent", method)
        finally:
            if parent.poll() is None:
                parent.kill()
