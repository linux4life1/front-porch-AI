# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Check the packaged Flutter host with a real in-flight voice request."""

import os
from pathlib import Path
import signal
import subprocess
import sys
import time

import psutil


def running(process):
    try:
        return process.is_running() and process.status() != psutil.STATUS_ZOMBIE
    except psutil.NoSuchProcess:
        # The helper can exit between the two observations.
        return False


def check(executable, root, action):
    result = root / f"creator-{action}.txt"
    stop = result.with_suffix(".txt.stop")
    result.unlink(missing_ok=True)
    stop.unlink(missing_ok=True)
    env = {
        **os.environ,
        "FPAI_ZONOS3_PROBE_ROOT": str(root),
        "FPAI_ZONOS3_PROBE_RESULT": str(result),
        "FPAI_ZONOS3_PROBE_MODE": "creator-lifetime",
    }
    host = subprocess.Popen([executable], env=env)
    helper = None
    try:
        parent = psutil.Process(host.pid)
        deadline = time.monotonic() + 120
        while host.poll() is None and time.monotonic() < deadline:
            for child in parent.children():
                try:
                    if Path(child.name()).stem == "fpai_voice_creator" and "qwen" in child.cmdline():
                        helper = child
                        break
                except psutil.NoSuchProcess:
                    continue
            if helper:
                break
            time.sleep(0.05)
        if not helper:
            raise RuntimeError(result.read_text() if result.exists() else "Qwen did not start")
        time.sleep(1.2)
        assert running(helper) and host.poll() is None, "Generation ended before interruption"
        start = time.monotonic()
        if action == "shutdown":
            stop.touch()
        elif action == "interrupt":
            host.send_signal(signal.SIGINT)
        elif action == "terminate":
            host.terminate()
        else:
            host.kill()
        while running(helper):
            if time.monotonic() - start > 5:
                raise RuntimeError(f"Worker survived {action}")
            time.sleep(0.02)
        elapsed = round(1000 * (time.monotonic() - start))
        status = host.wait(timeout=10)
        if action == "shutdown":
            assert status == 0 and "shutdown completed" in result.read_text(), status
        elif action in ("terminate", "interrupt") and os.name != "nt":
            assert status == 0, f"Expected the application signal handler for {action}"
        else:
            assert status != 0, "Expected forced parent loss"
        print(f"{sys.platform} {action}: Qwen worker stopped in {elapsed} ms", flush=True)
    finally:
        if host.poll() is None:
            host.kill()
            host.wait(timeout=10)
        if helper and running(helper):
            helper.kill()


if __name__ == "__main__":
    app, directory = map(Path, sys.argv[1:])
    # Windows has no Dart SIGINT/SIGTERM handlers. Its terminate() and kill()
    # use the same API, so one forced exit covers both.
    signals = () if os.name == "nt" else ("interrupt", "terminate")
    for operation in ("shutdown", *signals, "kill", "shutdown"):
        check(app.resolve(), directory.resolve(), operation)
