#!/usr/bin/env python3
"""Compare the full-size runs with the authors' counts and the stored image sizes.

Inputs (downloaded from the run outdirs, see docs/full_size_report.md):
  --authors   authors_counts.tsv (authors_counts.py)
  --summary   MODE=PATH to a run's summary/spot_summary.tsv, once per plane mode
  --io        MODE=DIR holding that run's <image_id>.io.json files
  --listing   `aws s3 ls --recursive` of the ingested zarr/ prefix
Outputs, in --outdir:
  stored_sizes.tsv   per image: bytes and objects at level 0 and in all levels
  io_per_image.tsv   per image and mode: bytes the reader fetched, chunk count, fraction of stored bytes
  correlation.json   Pearson and Spearman r and n per mode, plus io totals
  scatter.png        pipeline spot count against the authors' STL1 total, one panel per mode
Needs numpy and matplotlib.
"""
import argparse
import csv
import json
import math
import re
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402


def ranks(x):
    """Average ranks (ties share the mean rank), as in Spearman's rho."""
    order = np.argsort(x, kind="mergesort")
    r = np.empty(len(x))
    xs = np.asarray(x)[order]
    i = 0
    while i < len(x):
        j = i
        while j + 1 < len(x) and xs[j + 1] == xs[i]:
            j += 1
        r[order[i : j + 1]] = (i + j) / 2 + 1
        i = j + 1
    return r


def pearson(x, y):
    x, y = np.asarray(x, float), np.asarray(y, float)
    if x.std() == 0 or y.std() == 0:
        return float("nan")
    return float(np.corrcoef(x, y)[0, 1])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--authors", required=True)
    ap.add_argument("--summary", action="append", required=True)
    ap.add_argument("--io", action="append", required=True)
    ap.add_argument("--listing", required=True)
    ap.add_argument("--outdir", required=True)
    a = ap.parse_args()
    out = Path(a.outdir)

    # stored sizes from the listing: <id>.ome.zarr/0/<level>/...
    pat = re.compile(r"zarr/(\d+)\.ome\.zarr/(.*)$")
    stored = defaultdict(lambda: [0, 0, 0, 0])
    for line in open(a.listing):
        parts = line.split(None, 3)
        if len(parts) < 4:
            continue
        m = pat.search(parts[3].strip())
        if not m:
            continue
        size, key = int(parts[2]), m.group(2)
        s = stored[m.group(1)]
        s[2] += size
        s[3] += 1
        if key.startswith("0/0/"):
            s[0] += size
            s[1] += 1
    with open(out / "stored_sizes.tsv", "w") as f:
        f.write("image_id\tlevel0_bytes\tlevel0_objects\tall_bytes\tall_objects\n")
        for k in sorted(stored):
            f.write(k + "\t" + "\t".join(map(str, stored[k])) + "\n")

    authors = {r["image_id"]: r for r in csv.DictReader(open(a.authors), delimiter="\t")}
    result = {"modes": {}}
    io_rows = []
    modes = []
    for spec, iospec in zip(a.summary, a.io):
        mode, path = spec.split("=", 1)
        _, iodir = iospec.split("=", 1)
        modes.append(mode)
        rows = list(csv.DictReader(open(path), delimiter="\t"))
        counts = {r["image_id"]: int(r["spot_count"]) for r in rows}
        pairs = [
            (i, counts[i], float(authors[i]["stl1_tmr_total"]))
            for i in sorted(counts)
            if i in authors and authors[i]["status"] == "ok" and authors[i]["stl1_tmr_total"] != ""
        ]
        x = [p[2] for p in pairs]
        y = [p[1] for p in pairs]
        c = np.array(y)
        res = {
            "images_in_summary": len(rows),
            "n": len(pairs),
            "pearson_r": pearson(x, y),
            "spearman_r": pearson(ranks(x), ranks(y)),
            "spot_count_total": int(c.sum()),
            "spot_count_median": float(np.median(c)),
            "spot_count_max": int(c.max()),
            "images_with_zero_spots": int((c == 0).sum()),
        }
        # per-image reader I/O
        fracs, total_read, total_l0 = [], 0, 0
        for j in sorted(Path(iodir).glob("*.io.json")):
            d = json.load(open(j))
            iid = j.name.split(".")[0]
            l0, allb = stored[iid][0], stored[iid][2]
            read = int(d["bytes_read"])
            nchunks = len(d.get("chunk_keys", []))
            io_rows.append([iid, mode, read, nchunks, l0, allb, f"{read / allb:.5f}" if allb else ""])
            if allb:
                fracs.append(read / allb)
                total_read += read
                total_l0 += allb
        if fracs:
            res["io"] = {
                "images": len(fracs),
                "bytes_read_total": total_read,
                "stored_bytes_total": total_l0,
                "fraction_total": total_read / total_l0,
                "fraction_median": float(np.median(fracs)),
                "fraction_max": float(np.max(fracs)),
            }
        result["modes"][mode] = res
        result["modes"][mode]["_pairs"] = pairs

    with open(out / "io_per_image.tsv", "w") as f:
        f.write("image_id\tmode\tbytes_read\tchunks_read\tstored_level0_bytes\tstored_all_bytes\tfraction_of_stored\n")
        for r in sorted(io_rows):
            f.write("\t".join(map(str, r)) + "\n")

    fig, axes = plt.subplots(1, len(modes), figsize=(5.5 * len(modes), 4.6), squeeze=False)
    for ax, mode in zip(axes[0], modes):
        r = result["modes"][mode]
        pairs = r.pop("_pairs")
        ax.scatter([p[2] for p in pairs], [p[1] for p in pairs], s=12, alpha=0.6, color="#3b6ea5")
        ax.set_xlabel("Authors' STL1 (TMR) mRNA per image (sum over cells)")
        ax.set_ylabel("Pipeline spot count (2D, tutorial values)")
        fmt = lambda v: "n/a" if math.isnan(v) else f"{v:.3f}"  # noqa: E731
        ax.set_title(f"{mode}: Pearson {fmt(r['pearson_r'])}, Spearman {fmt(r['spearman_r'])}, n={r['n']}", fontsize=10)
        ax.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(out / "scatter.png", dpi=110)

    json.dump(result, open(out / "correlation.json", "w"), indent=2, allow_nan=True)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
