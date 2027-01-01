"""Final Fantasy IX - PS5 jump rope via official PS Remote Play on Android and ADB.

Fixed logical frequency: 30000/1001 ticks/s (approximately 29.97 Hz). Touch duration: 133 ms.
Requires an authorized Android device over USB and a visible virtual Cross button.
No fixed jump limit: F9/Q stops the attempt, Enter starts another one manually.
Does not read the game score or confirm that the PS5 received individual commands.
Python 3.11+; no third-party Python packages. Requires the external adb executable.
"""
from __future__ import annotations
import argparse
import itertools
import math
import os
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from fractions import Fraction

LOGIC_HZ = Fraction(30000, 1001)
HOLD_MS = 133


@dataclass(frozen=True)
class CommandWindow:
    score: int
    start: int
    last: int
    increment: int
    next_count: int

    @property
    def center(self):
        return Fraction(self.start + self.last, 2)


def command_windows():
    """Generate command windows from the rope phase, with no score limit.

    The phase and its increments remain integers. After 300 jumps, the final
    increment of 14 persists; the same model generates all subsequent deadlines.
    """
    score = 0
    phase = previous = 128
    speed = 8
    alternating = False
    eligible = []

    for tick in itertools.count():
        if tick and previous < 88 <= phase:
            score += 1
            if score > 1:
                first, increment = eligible[0]
                last = eligible[-1][0]
                yield CommandWindow(score - 1, first, last, increment, tick)
                eligible.clear()

            speed, alternating = {
                20: (10, False),
                50: (12, False),
                100: (13, False),
                200: (speed, True),
                300: (14, False),
            }.get(score, (speed, alternating))

        previous, phase = phase, phase + speed

        if phase >= 160:
            if alternating:
                speed += 4 if score % 2 == 0 else -4
            phase = 0

        if score and phase < 80:
            eligible.append((tick, speed))


def ns(ticks):
    """Convert absolute ticks to nanoseconds with a single rounding step."""
    return round(Fraction(ticks) * 1_000_000_000 / LOGIC_HZ)


# Poll console only; no global hotkey or keyboard injection.
def stop_requested():
    if os.name != "nt":
        return False
    import msvcrt
    while msvcrt.kbhit():
        key = msvcrt.getwch()
        if key in ("\x00", "\xe0"):
            if msvcrt.getwch() == "C":  # F9
                return True
        elif key.lower() == "q" or key == "\x1b":
            return True
    return False


def wait_until_ns(target, allow_stop=True):
    while True:
        if allow_stop and stop_requested():
            return False
        remain = target - time.perf_counter_ns()
        if remain <= 0:
            return True
        if remain > 3_000_000:
            time.sleep(min(0.01, (remain - 2_000_000)/1e9))


def adb_base(args, exe):
    proc = subprocess.run([exe, "devices"], capture_output=True, text=True,
                          timeout=10, check=True)
    devices = []
    for line in proc.stdout.splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[1] == "device":
            devices.append(fields[0])
    if args.serial:
        if args.serial not in devices:
            raise RuntimeError("The specified device is not connected or authorized.")
        serial = args.serial
    elif len(devices) == 1:
        serial = devices[0]
    else:
        raise RuntimeError(f"Expected exactly one authorized Android device, found {len(devices)}. Use adb devices or --serial.")
    base = [exe, "-s", serial]
    # Check the authorized shell/transport BEFORE preparing the game.
    subprocess.run(base + ["shell", "true"], capture_output=True, timeout=10, check=True)
    return base


def stop_adb_server(exe):
    """Stop the shared ADB server on program exit, not between attempts."""
    try:
        subprocess.run([exe, "kill-server"], stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, encoding="utf-8",
                       errors="replace", timeout=5, check=True,
                       creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except (OSError, subprocess.SubprocessError, KeyboardInterrupt) as exc:
        detail = str(exc) or "interrupted"
        print(f"ADB WARNING: Could not stop the server: {detail}. "
              "Run 'adb kill-server' manually if needed.", file=sys.stderr)
    else:
        print("ADB server stopped.")


def send_touch(base, x, y):
    """Send one stationary touch and return its local start time and status."""
    cmd = base + ["shell", "input", "swipe", str(x), str(y), str(x), str(y), str(HOLD_MS)]
    before = time.perf_counter_ns()
    try:
        # No shell=True; the command is only a single Android touch.
        with subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True, encoding="utf-8",
                              errors="replace",
                              creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)) as proc:
            try:
                out, err = proc.communicate(timeout=3)
                detail = (err or out).strip()[:500]
                if proc.returncode != 0 or "exception" in detail.lower() or "error:" in detail.lower():
                    return before, "adb_error", detail
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.communicate()
                return before, "timeout", "ADB did not return within 3 seconds; touch status uncertain; do not resend."
            except KeyboardInterrupt:
                # The swipe already requested has its own bounded duration.
                # Let it finish instead of injecting a second touch.
                try:
                    proc.communicate(timeout=2)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.communicate()
                return before, "interrupted", ""
    except OSError as exc:
        return before, "os_error", str(exc)
    return before, "returned", ""


def run_attempt(base, args):
    """Execute the absolute schedule without logging or retaining per-jump records."""
    returned = 0
    try:
        print(f"Starting in {args.delay:g}s. Press F9, Q or Esc to stop (Windows console).", flush=True)
        if not wait_until_ns(time.perf_counter_ns() + round(args.delay * 1e9)):
            return "cancelled before X0", returned, ""

        origin, status, detail = send_touch(base, args.x, args.y)
        if status != "returned":
            return status, returned, detail
        returned += 1

        for w in command_windows():
            # All deadlines are relative to the same X0, never to the previous command.
            target = origin + ns(w.center)
            latest = origin + ns(w.last - Fraction(1, 2))
            if not wait_until_ns(target):
                return "stopped manually", returned, ""
            if time.perf_counter_ns() > latest:
                return "local deadline outside the predicted window", returned, ""

            _, status, detail = send_touch(base, args.x, args.y)
            if status != "returned":
                return status, returned, detail
            returned += 1
    except KeyboardInterrupt:
        return "stopped with Ctrl+C", returned, ""


def parse_args():
    parser = argparse.ArgumentParser(description="FFIX PS5 - Android ADB 30000/1001 Hz (29.97 Hz)")
    parser.add_argument("--x", type=int, default=811, help="Cross button X coordinate")
    parser.add_argument("--y", type=int, default=1664, help="Cross button Y coordinate")
    parser.add_argument("--delay", type=float, default=5, help="seconds before starting")
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial", default=None, help="device serial if multiple Android devices are connected")
    args = parser.parse_args()
    if min(args.x, args.y) < 0 or not math.isfinite(args.delay) or args.delay < 0:
        parser.error("invalid coordinates or startup delay")
    return args


def main():
    args = parse_args()
    exe = shutil.which(args.adb)
    if not exe:
        raise SystemExit("ADB ERROR: adb not found. Install Android SDK Platform Tools and reopen your terminal.")

    try:
        try:
            base = adb_base(args, exe)
        except (RuntimeError, OSError, subprocess.SubprocessError) as exc:
            raise SystemExit(f"ADB ERROR: {exc}") from exc

        print(f"FFIX Android | {float(LOGIC_HZ):.9f} Hz ({LOGIC_HZ}) | touch duration {HOLD_MS} ms | ({args.x}, {args.y})")
        print("No fixed jump limit. Stop manually if Vivi trips or a game dialog appears.")

        while True:
            try:
                answer = input("Set the score to 0 with the exclamation bubble and virtual controls visible. Enter starts; Q quits: ").strip().lower()
            except (EOFError, KeyboardInterrupt):
                break
            if answer == "q":
                break
            if answer:
                continue
            reason, returned, detail = run_attempt(base, args)
            print(f"\nEND | {reason} | {returned} ADB commands returned")
            if detail:
                print(detail)
            print("The number of commands is not the confirmed in-game score.")
            print("Reset the minigame manually on your phone.")
    finally:
        stop_adb_server(exe)


if __name__ == "__main__":
    main()
