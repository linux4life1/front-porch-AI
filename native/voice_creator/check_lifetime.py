# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Exercise the production pipe watcher on each native CI platform."""

import os
from pathlib import Path
import subprocess
import sys

binary = Path(sys.argv[1]) / ("voice-lifetime-smoke.exe" if os.name == "nt" else "voice-lifetime-smoke")
with subprocess.Popen([binary], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as helper:
    try:
        ready, threads = helper.stdout.readline().split()
        assert ready == b"ready" and 1 <= int(threads) <= 12
        assert helper.poll() is None
        helper.stdin.close()
        assert helper.wait(timeout=3) == 3
        print("Pipe close stopped the worker. CPU budget", int(threads))
    finally:
        if helper.poll() is None:
            helper.kill()
