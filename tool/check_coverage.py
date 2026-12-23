#!/usr/bin/env python3
"""Check line coverage from an lcov report, excluding generated files.

Usage:
    python3 tool/check_coverage.py [lcov_path]

Defaults to ``coverage/lcov.info`` and exits non-zero when the coverage is
below ``THRESHOLD`` or when the report is missing, empty or malformed.
"""

from __future__ import annotations

import sys
from pathlib import Path

DEFAULT_LCOV_PATH = Path("coverage/lcov.info")
THRESHOLD = 92.0
GENERATED_SUFFIXES = (".g.dart", ".freezed.dart", ".mocks.dart")


def parse_lcov(text: str) -> dict[str, dict[int, int]]:
    """Parse lcov line data into ``path -> {line_number: hits}``."""
    files: dict[str, dict[int, int]] = {}
    current: str | None = None
    for lineno, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line:
            continue
        if line.startswith("SF:"):
            source = line[3:].strip()
            if not source:
                raise ValueError(f"line {lineno}: empty SF path")
            current = source.replace("\\", "/")
            files.setdefault(current, {})
        elif line.startswith("DA:"):
            if current is None:
                raise ValueError(f"line {lineno}: DA record before SF")
            parts = line[3:].split(",")
            if len(parts) < 2:
                raise ValueError(f"line {lineno}: malformed DA record: {line}")
            try:
                line_no = int(parts[0])
                hits = int(parts[1])
            except ValueError as error:
                raise ValueError(
                    f"line {lineno}: malformed DA record: {line}"
                ) from error
            if line_no <= 0 or hits < 0:
                raise ValueError(f"line {lineno}: invalid DA values: {line}")
            per_line = files[current]
            per_line[line_no] = max(per_line.get(line_no, 0), hits)
    if not files or not any(files.values()):
        raise ValueError("no line coverage records found")
    return files


def is_generated(path: str) -> bool:
    normalized = path.replace("\\", "/")
    return any(normalized.endswith(suffix) for suffix in GENERATED_SUFFIXES)


def check_coverage(lcov_path: Path, threshold: float) -> int:
    try:
        text = lcov_path.read_text(encoding="utf-8-sig")
    except FileNotFoundError:
        print(f"error: coverage file not found: {lcov_path}", file=sys.stderr)
        return 1
    except UnicodeDecodeError as error:
        print(f"error: cannot decode {lcov_path} as UTF-8: {error}", file=sys.stderr)
        return 1
    except OSError as error:
        print(f"error: cannot read {lcov_path}: {error}", file=sys.stderr)
        return 1
    try:
        files = parse_lcov(text)
    except ValueError as error:
        print(f"error: malformed coverage report {lcov_path}: {error}", file=sys.stderr)
        return 1

    covered = 0
    total = 0
    for path, lines in files.items():
        if is_generated(path):
            continue
        total += len(lines)
        covered += sum(1 for hits in lines.values() if hits > 0)

    if total == 0:
        print(
            f"error: no non-generated source files found in {lcov_path}",
            file=sys.stderr,
        )
        return 1

    percent = 100.0 * covered / total
    print(
        f"Coverage (excluding generated files): "
        f"{percent:.2f}% ({covered}/{total} lines)",
        flush=True,
    )
    if percent < threshold:
        print(
            f"error: coverage {percent:.2f}% is below the required "
            f"{threshold:.2f}% threshold",
            file=sys.stderr,
        )
        return 1
    print(f"Coverage threshold met (minimum {threshold:.2f}%).")
    return 0


def main(argv: list[str]) -> int:
    if len(argv) > 2:
        print("usage: check_coverage.py [lcov_path]", file=sys.stderr)
        return 1
    lcov_path = Path(argv[1]) if len(argv) == 2 else DEFAULT_LCOV_PATH
    return check_coverage(lcov_path, THRESHOLD)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
