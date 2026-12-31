"""Read Farol observer JSON lines from stdin. Classify evidence, never change a host."""
from collections import Counter
from datetime import datetime
import json
import sys

from farol import decode_json


def summarize(samples):
    first = previous = epoch = None
    longest_gap = 0
    counts = Counter()
    delays = Counter()
    for sample in samples:
        stamp = datetime.fromisoformat(sample["observedAt"].replace("Z", "+00:00"))
        if stamp.tzinfo is None or (previous and stamp <= previous):
            raise ValueError("timestamps must increase and include a timezone")
        if previous:
            longest_gap = max(longest_gap, (stamp - previous).total_seconds())
        first, previous = first or stamp, stamp
        state = sample["state"]
        if state not in ("healthy", "check_failed", "drained", "signal_lost", "unreachable"):
            raise ValueError("invalid state")
        counts[state] += 1
        if state != "healthy":
            continue
        current = sample.get("epoch")
        if not isinstance(current, str) or not current or (epoch and epoch != current):
            delays["enrollment_changed_or_missing"] += 1
        epoch = epoch or current
        age = sample.get("canaryAgeSeconds")
        if type(age) is not int or not 0 <= age < 3600:
            delays["stale_or_missing_canary"] += 1
        if (sample.get("healthy") is not True or sample.get("drained") is not False
                or type(sample.get("held")) is not int or sample["held"] != 0 or sample.get("reasons") != []):
            delays["inconsistent_health"] += 1
        if sample.get("backup") != "exported_not_restore_verified":
            delays["no_recent_export"] += 1

    span = (previous - first).total_seconds() if first else 0
    total = sum(counts.values())
    complete = span >= 72 * 3600 and total >= 8641 and longest_gap <= 45
    clean = complete and counts["healthy"] == total and not delays
    return {"continuousMonitoring": complete, "cleanWindow": clean, "elapsedSeconds": span,
            "maxGapSeconds": longest_gap, "samples": total, "states": dict(counts), "flags": dict(delays)}


def main(stream):
    def records():
        while True:
            line = stream.readline(16385)
            if not line:
                return
            if len(line) > 16384 or not line.endswith(b"\n"):
                raise ValueError("partial or oversized sample")
            yield decode_json(line)

    try:
        result = summarize(records())
    except (AttributeError, KeyError, TypeError, ValueError, OverflowError, RecursionError):
        print('{"cleanWindow":false,"error":"invalid_observations"}')
        return 2
    print(json.dumps(result, sort_keys=True))
    return 0 if result["cleanWindow"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.stdin.buffer))
