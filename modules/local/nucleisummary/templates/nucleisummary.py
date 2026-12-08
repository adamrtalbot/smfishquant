#!/usr/bin/env python3
"""One row per plane (image and plane): metadata, object count and statistics of the Galaxy feature table.

Rendered by Nextflow (template directive) with PREFIX and ROWS_B64. Statistics are plain Python
(statistics module). A feature table with a header and no rows (or an empty file) has
n_objects 0 and empty statistics.
"""

import base64
import csv
import json
import platform
import statistics

# The rows (one per image: meta columns and staged TSV name) arrive base64-encoded, so that
# backslashes or quotes in a meta value can never break the rendered Python string literal.
ROWS = json.loads(base64.b64decode("${groovy.json.JsonOutput.toJson([metas, (tsvs instanceof List ? tsvs : [tsvs])].transpose().collect { meta, tsv -> [meta.id] + ['image_id', 'plane', 'channel', 'z', 't', 'projection', 'dataset', 'timepoint', 'replicate'].collect { key -> meta[key] == null ? '' : meta[key] } + [tsv.name] }).bytes.encodeBase64().toString()}").decode("utf-8"))
PREFIX = "${prefix}"
TASK_PROCESS = "${task.process}"

COLUMNS = ["image_id", "plane", "channel", "z", "t", "projection", "dataset", "timepoint", "replicate",
           "n_objects", "area_mean", "area_median", "mean_intensity_mean"]


def fmt(x):
    return "" if x is None else format(x, ".10g")


def read_features(path):
    with open(path, newline="") as fh:
        lines = [ln for ln in fh.read().splitlines() if ln.strip()]
    if not lines:
        return [], []
    reader = csv.DictReader(lines, delimiter="\\t")
    rows = list(reader)
    return [float(r["area"]) for r in rows], [float(r["mean_intensity"]) for r in rows]


table = []
samples = []
for sample, image_id, plane, channel, z, t, projection, dataset, timepoint, replicate, tsv in ROWS:
    area, intensity = read_features(tsv)
    n = len(area)
    stats = [
        statistics.fmean(area) if n else None,
        statistics.median(area) if n else None,
        statistics.fmean(intensity) if n else None,
    ]
    table.append([image_id, plane, channel, z, t, projection, dataset, timepoint, replicate, n] + [fmt(s) for s in stats])
    samples.append(sample)

with open(f"{PREFIX}.tsv", "w", newline="") as fh:
    w = csv.writer(fh, delimiter="\\t", lineterminator="\\n")
    w.writerow(COLUMNS)
    w.writerows(table)

# MultiQC custom content: one row per plane, the sample name is the plane's id (<image_id>_<plane>), unique per plane
header = """# id: 'nuclei_summary'
# section_name: 'Nuclei summary'
# description: 'Nuclei segmented per image: object count, area (pixels) and mean intensity per object.'
# plot_type: 'table'
# pconfig:
#     id: 'nuclei_summary_table'
#     title: 'Nuclei summary'
"""
with open(f"{PREFIX}_mqc.tsv", "w", newline="") as fh:
    fh.write(header)
    w = csv.writer(fh, delimiter="\\t", lineterminator="\\n")
    w.writerow(["Sample"] + COLUMNS)
    w.writerows([[s] + row for s, row in zip(samples, table)])

with open("versions.yml", "w") as fh:
    fh.write(f'"{TASK_PROCESS}":\\n')
    fh.write(f"    python: {platform.python_version()}\\n")
