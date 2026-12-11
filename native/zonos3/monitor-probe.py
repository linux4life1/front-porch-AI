#!/usr/bin/env python3
"""Capture a dedicated PulseAudio/PipeWire monitor for the Linux native proof."""
# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
from array import array
import json
import os
from pathlib import Path
import secrets
import statistics
import subprocess
import sys
import threading
import time


def record(capture, raw_path, activity):
    with raw_path.open("wb") as raw:
        while block := capture.stdout.read(1764):
            timestamp = time.monotonic_ns() / 1_000_000
            samples = array("h", block[:len(block) & ~1])
            if sys.byteorder != "little":
                samples.byteswap()
            activity.append((timestamp, max(map(abs, samples), default=0)))
            raw.write(block)


def main():
    if len(sys.argv) not in (7, 8):
        raise SystemExit(
            "usage: monitor-probe.py PROBE MODEL STEER REFERENCE SECOND_REFERENCE OUTPUT [--device-only]"
        )
    exe, model, bundle, first, second, output, *extra = sys.argv[1:]
    destination = Path(output)
    destination.mkdir(parents=True, exist_ok=True)
    sink = "fpai_zonos3_" + secrets.token_hex(5)
    module = subprocess.check_output([
        "pactl", "load-module", "module-null-sink", f"sink_name={sink}", "rate=44100", "channels=1"
    ], text=True).strip()
    capture = None
    observer = None
    activity = []
    children = set()
    high_water = 0
    try:
        capture = subprocess.Popen([
            "parec", f"--device={sink}.monitor", "--format=s16le", "--rate=44100",
            "--channels=1", "--latency-msec=20", "--raw"
        ], stdout=subprocess.PIPE)
        observer = threading.Thread(target=record, args=(capture, destination / "loopback.s16le", activity))
        observer.start()
        env = {**os.environ, "PULSE_SINK": sink}
        with (destination / "probe.log").open("w") as report:
            probe = subprocess.Popen(
                [exe, model, bundle, first, second, output, *extra],
                env=env, stdout=report, stderr=subprocess.STDOUT)
            proc = Path("/proc") / str(probe.pid)
            while probe.poll() is None:
                try:
                    status = (proc / "status").read_text().splitlines()
                    peak = next(line.split()[1] for line in status if line.startswith("VmHWM:"))
                    high_water = max(high_water, int(peak))
                    for task in (proc / "task").glob("*/children"):
                        children.update(task.read_text().split())
                except (OSError, StopIteration):
                    pass
                time.sleep(0.01)
        time.sleep(0.25)
        if probe.returncode:
            raise SystemExit(f"probe failed ({probe.returncode}); see {destination / 'probe.log'}")
    finally:
        if capture is not None:
            capture.terminate()
            capture.wait(timeout=5)
        if observer is not None:
            observer.join(timeout=5)
        subprocess.run(["pactl", "unload-module", module], check=True)

    begins = []
    stop_begin = None
    stop = None
    fresh = None
    for line in (destination / "probe.log").read_text().splitlines():
        if line.startswith("device_begin "):
            _, name, when = line.split()
            begins.append((name, float(when)))
        if line.startswith("queued_stop_begin "):
            stop_begin = float(line.split()[1])
        if line.startswith("queued_stop_issued "):
            stop = float(line.split()[1])
        if line.startswith("fresh_owner_begin "):
            fresh = float(line.split()[1])
    if len(begins) != 3 or stop_begin is None or stop is None or fresh is None:
        raise SystemExit("probe did not reach the complete loopback sequence")
    active = [timestamp for timestamp, peak in activity if peak > 150]
    onset = {}
    for (name, timestamp), end in zip(begins, [timestamp for _, timestamp in begins[1:]] + [stop_begin]):
        onset[name] = round(min(frame for frame in active if timestamp <= frame < end) - timestamp, 2)
    last_old_audio = max(frame for frame in active if stop_begin <= frame < fresh)
    first_new_audio = min(frame for frame in active if frame >= fresh)
    summary = {
        "loopback_first_non_silent_ms": onset,
        "loopback_stop_tail_ms": round(max(0, last_old_audio - stop), 2),
        "fresh_owner_first_non_silent_ms": round(first_new_audio - fresh, 2),
        "observed_child_pids": sorted(children),
        "peak_rss_kib": high_water,
        "observed_frames": (destination / "loopback.s16le").stat().st_size // 2,
        "median_observer_period_ms": round(statistics.median(
            b[0] - a[0] for a, b in zip(activity, activity[1:])), 2),
    }
    (destination / "loopback.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))
    if summary["loopback_stop_tail_ms"] > 250 or children:
        raise SystemExit("failed Stop or process-ownership proof")


if __name__ == "__main__":
    main()
