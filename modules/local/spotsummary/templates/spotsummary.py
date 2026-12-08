#!/usr/bin/env python3
"""One row per plane (image and plane): metadata, spot count and intensity statistics of its Galaxy spot table.

Rendered by Nextflow (template directive) with PREFIX and ROWS_B64. Statistics are plain Python
(statistics module); sd is the sample standard deviation (n-1) and is empty for fewer than
two spots. An image without spots (empty table, no header) has count 0 and empty statistics.
"""

import base64
import csv
import json
import platform
import statistics

# Keeps falsy but valid values (z 0, timepoint 0) instead of turning them into ''.
# The rows (one per image: meta columns and staged TSV name) arrive base64-encoded, so that
# backslashes or quotes in a meta value can never break the rendered Python string literal.
ROWS = json.loads(base64.b64decode("${groovy.json.JsonOutput.toJson([metas, (tsvs instanceof List ? tsvs : [tsvs])].transpose().collect { meta, tsv -> [meta.id] + ['image_id', 'plane', 'channel', 'z', 't', 'projection', 'dataset', 'timepoint', 'replicate'].collect { key -> meta[key] == null ? '' : meta[key] } + [tsv.name] }).bytes.encodeBase64().toString()}").decode("utf-8"))
PREFIX = "${prefix}"
TASK_PROCESS = "${task.process}"

COLUMNS = ["image_id", "plane", "channel", "z", "t", "projection", "dataset", "timepoint", "replicate",
           "spot_count", "intensity_mean", "intensity_median", "intensity_sd",
           "intensity_min", "intensity_max"]


def fmt(x):
    return "" if x is None else format(x, ".10g")


def intensities(path):
    with open(path, newline="") as fh:
        lines = [ln for ln in fh.read().splitlines() if ln.strip()]
    if not lines:
        return []
    reader = csv.DictReader(lines, delimiter="\\t")
    return [float(r["intensity"]) for r in reader]


table = []
samples = []
for sample, image_id, plane, channel, z, t, projection, dataset, timepoint, replicate, tsv in ROWS:
    v = intensities(tsv)
    n = len(v)
    stats = [
        statistics.fmean(v) if n else None,
        statistics.median(v) if n else None,
        statistics.stdev(v) if n > 1 else None,
        min(v) if n else None,
        max(v) if n else None,
    ]
    table.append([image_id, plane, channel, z, t, projection, dataset, timepoint, replicate, n] + [fmt(s) for s in stats])
    samples.append(sample)

with open(f"{PREFIX}.tsv", "w", newline="") as fh:
    w = csv.writer(fh, delimiter="\\t", lineterminator="\\n")
    w.writerow(COLUMNS)
    w.writerows(table)

# MultiQC custom content: one row per plane, the sample name is the plane's id (<image_id>_<plane>), unique per plane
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
    w = csv.writer(fh, delimiter="\\t", lineterminator="\\n")
    w.writerow(["Sample"] + COLUMNS)
    w.writerows([[s] + row for s, row in zip(samples, table)])

with open("versions.yml", "w") as fh:
    fh.write(f'"{TASK_PROCESS}":\\n')
    fh.write(f"    python: {platform.python_version()}\\n")
