#!/usr/bin/env python3
"""One row per image: metadata, spot count and intensity statistics of its Galaxy spot table.

Usage: spotsummary.py rows.json PREFIX. Statistics are plain Python
(statistics module); sd is the sample standard deviation (n-1) and is empty for fewer than
two spots. An image without spots (empty table, no header) has count 0 and empty statistics.
"""

import csv
import json
import statistics
import sys

ROWS = json.load(open(sys.argv[1]))
PREFIX = sys.argv[2]

COLUMNS = ["image_id", "dataset", "timepoint", "replicate", "channel", "z",
           "spot_count", "intensity_mean", "intensity_median", "intensity_sd",
           "intensity_min", "intensity_max"]


def fmt(x):
    return "" if x is None else format(x, ".10g")


def intensities(path):
    with open(path, newline="") as fh:
        lines = [ln for ln in fh.read().splitlines() if ln.strip()]
    if not lines:
        return []
    reader = csv.DictReader(lines, delimiter="\t")
    return [float(r["intensity"]) for r in reader]


table = []
for image_id, dataset, timepoint, replicate, channel, z, tsv in ROWS:
    v = intensities(tsv)
    n = len(v)
    stats = [
        statistics.fmean(v) if n else None,
        statistics.median(v) if n else None,
        statistics.stdev(v) if n > 1 else None,
        min(v) if n else None,
        max(v) if n else None,
    ]
    table.append([image_id, dataset, timepoint, replicate, channel, z, n] + [fmt(s) for s in stats])

with open(f"{PREFIX}.tsv", "w", newline="") as fh:
    w = csv.writer(fh, delimiter="\t", lineterminator="\n")
    w.writerow(COLUMNS)
    w.writerows(table)

# MultiQC custom content: table with the image id as the sample name
header = """# id: 'spot_summary'
# section_name: 'Spot summary'
# description: 'Spots detected per image (Galaxy spot_detection_2d): count and statistics of the spot intensity (mean of the CLAHE image in the spot).'
# plot_type: 'table'
# pconfig:
#     id: 'spot_summary_table'
#     title: 'Spot summary'
"""
with open(f"{PREFIX}_mqc.tsv", "w", newline="") as fh:
    fh.write(header)
    w = csv.writer(fh, delimiter="\t", lineterminator="\n")
    w.writerow(["Image"] + COLUMNS[1:])
    w.writerows(table)
