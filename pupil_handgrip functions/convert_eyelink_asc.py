#!/usr/bin/env python3
from __future__ import annotations

import argparse
import csv
import math
import re
from bisect import bisect_left
from pathlib import Path
from typing import Iterable, List, Optional


SAMPLE_HEADER = [
    "time",
    "left_x",
    "left_y",
    "left_pupil",
    "right_x",
    "right_y",
    "right_pupil",
    "trigger",
]

MSG_RE = re.compile(r"^MSG\s+(\d+)\s+(.*)$")
INT_ONLY_RE = re.compile(r"^[+-]?\d+$")
TRIGGER_KEYWORD_RE = re.compile(r"\b(?:trigger|code)\b", re.IGNORECASE)
ANY_INT_RE = re.compile(r"(?<![\d.])[+-]?\d+(?![\d.])")


def safe_float(token: str) -> float:
    token = token.strip()
    if not token or token == ".":
        return math.nan
    try:
        return float(token)
    except ValueError:
        return math.nan


def parse_trigger_message(message: str) -> Optional[int]:
    msg = message.strip()
    if not msg:
        return None
    if INT_ONLY_RE.fullmatch(msg):
        return int(msg)
    if TRIGGER_KEYWORD_RE.search(msg):
        ints = ANY_INT_RE.findall(msg)
        if ints:
            return int(ints[-1])
    return None


def nearest_index(sorted_values: List[int], target: int, tolerance: int = 2) -> Optional[int]:
    pos = bisect_left(sorted_values, target)
    candidates = []
    if pos < len(sorted_values):
        candidates.append(pos)
    if pos > 0:
        candidates.append(pos - 1)
    best_idx = None
    best_delta = None
    for idx in candidates:
        delta = abs(sorted_values[idx] - target)
        if delta <= tolerance and (best_delta is None or delta < best_delta or (delta == best_delta and idx > best_idx)):
            best_idx = idx
            best_delta = delta
    return best_idx


def write_csv(path: Path, header: Iterable[str], rows: Iterable[Iterable[float]]) -> None:
    with path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(list(header))
        writer.writerows(rows)


def convert_file(asc_path: Path, raw_csv_path: Path) -> None:
    rows: List[List[float]] = []
    sample_times: List[int] = []
    events = []
    sample_index_by_time = {}

    with asc_path.open("r", encoding="utf-8", errors="replace") as f:
        for line in f:
            stripped = line.strip()
            if not stripped:
                continue

            msg_match = MSG_RE.match(stripped)
            if msg_match:
                timestamp = int(msg_match.group(1))
                message = msg_match.group(2).strip()
                trigger = parse_trigger_message(message)
                events.append((timestamp, message, "" if trigger is None else trigger))
                continue

            first = stripped.split(None, 1)[0]
            if not first.isdigit():
                continue

            parts = stripped.split()
            if len(parts) < 7:
                continue

            time_val = int(parts[0])
            row = [
                float(time_val),
                safe_float(parts[1]) if len(parts) > 1 else math.nan,
                safe_float(parts[2]) if len(parts) > 2 else math.nan,
                safe_float(parts[3]) if len(parts) > 3 else math.nan,
                safe_float(parts[4]) if len(parts) > 4 else math.nan,
                safe_float(parts[5]) if len(parts) > 5 else math.nan,
                safe_float(parts[6]) if len(parts) > 6 else math.nan,
                0,
            ]
            sample_index_by_time[time_val] = len(rows)
            sample_times.append(time_val)
            rows.append(row)

    if not rows:
        raise RuntimeError(f"No sample rows found in {asc_path}")

    for timestamp, message, parsed_trigger in events:
        if parsed_trigger == "":
            continue
        idx = sample_index_by_time.get(timestamp)
        if idx is None:
            idx = nearest_index(sample_times, timestamp, tolerance=2)
        if idx is not None:
            rows[idx][7] = int(parsed_trigger)

    write_csv(raw_csv_path, SAMPLE_HEADER, rows)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Convert EyeLink ASC to raw sample CSV for eyecleaning_handgrip.m")
    parser.add_argument("asc_path", type=Path)
    parser.add_argument("--raw-csv", type=Path)
    args = parser.parse_args()

    asc_path = args.asc_path.resolve()
    out_dir = asc_path.parent
    stem = asc_path.stem
    # Strip _eye segment but keep any _sessionN suffix.
    # e.g. sub001_eye_session1 -> sub001_session1
    #      sub001_eye           -> sub001
    clean_stem = re.sub(r'_eye(?=_|$)', '', stem, flags=re.IGNORECASE)
    raw_csv = args.raw_csv or out_dir / f"{clean_stem}.csv"

    convert_file(asc_path, raw_csv)

    print(f"Saved raw CSV: {raw_csv}")
    print("\nRun eyecleaning_handgrip.m next for blink cleaning + interpolation.")


if __name__ == "__main__":
    main()
