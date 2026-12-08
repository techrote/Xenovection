#!/usr/bin/env python3
"""Recompute the narrow comparison from retained observations, without execution."""
import hashlib
import json
from pathlib import Path
import statistics

root = Path(__file__).resolve().parent
read = lambda path: json.loads(path.read_text())
summary = {
    "schema": "xenovection.small-allocator-comparison.v1",
    "source": read(root / "context-before.json"),
    "runs": {},
    "window_definition": "Before: [allocator start minus 1s, allocator start). After: [allocator end plus 0.5s, allocator end plus 1.5s). Values are sampled /proc VmRSS in kB (1024 bytes). Independent sequential processes; one observation per condition.",
}
for mode in ("observe", "trim"):
    folder = root / mode
    allocator = read(folder / "allocator-result.json")
    samples = [json.loads(line) for line in (folder / "rss.jsonl").read_text().splitlines()]

    def window(start, end):
        values = [int(row["VmRSS"].split()[0]) for row in samples
                  if "VmRSS" in row and start <= row["unix_time"] < end]
        return {"count": len(values), "median_kB": statistics.median(values),
                "min_kB": min(values), "max_kB": max(values)}

    before = window(allocator["started_unix"] - 1, allocator["started_unix"])
    after = window(allocator["finished_unix"] + .5, allocator["finished_unix"] + 1.5)
    summary["runs"][mode] = {
        "process": read(folder / "process-exit.json"),
        "control": read(folder / "control.json"),
        "allocator": allocator,
        "rss_before": before,
        "rss_after": after,
        "rss_median_change_kB": after["median_kB"] - before["median_kB"],
        "image_sha256": hashlib.sha256((folder / "scientific.png").read_bytes()).hexdigest(),
    }
summary["matching_pre_intervention_images"] = (
    summary["runs"]["observe"]["image_sha256"] == summary["runs"]["trim"]["image_sha256"]
)
summary["source_after"] = read(root / "context-after.json")
summary["source_unchanged"] = (
    all(summary["source_after"][key] == summary["source"][key]
        for key in ("files", "source_sha", "tree_sha"))
    and summary["source_after"]["clean"]
)
summary["scope"] = "Completed narrow process diagnostic on Linux llvmpipe, one paused Scientific scene only; no native Stress or full catalogue replay, no simulation advance, no allocator production change, no physical-GPU performance or diagnosis of prior resident-memory growth."
retained = read(root / "summary.json")
if summary != retained:
    raise SystemExit("Retained summary differs from recomputed observations")
print(json.dumps({"status": "MATCH", "runs": {
    mode: {key: row[key] for key in ("rss_before", "rss_after", "rss_median_change_kB")}
    for mode, row in summary["runs"].items()},
    "matching_images": summary["matching_pre_intervention_images"],
    "source_unchanged": summary["source_unchanged"]}, indent=2))
