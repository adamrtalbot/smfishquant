#!/usr/bin/env python3
"""Rebuild the authors' per-image STL1 (TMR) mRNA totals for the 337 idr0047 images.

Source (EBI FTP, read over http):
  <dataset>/#3_Results/Result_<dataset>_RNA_TMR_total.csv   one column per time point, one row per cell
  <dataset>/#2_Analyzed_images/M_Lab_<image>_CellInfo.csv    one row per segmented cell of that image

The result CSV has no image column. A time point's column is split into consecutive blocks of each
image's CellInfo row count, in image-number order (im1, im2, ...), as in docs/data_facts.md. A time point
is used only when the sum of its images' cell counts equals the number of non-empty cells in its column;
otherwise its images get status 'cells_mismatch' and no count.

Usage: python3 authors_counts.py assets/idr0047_manifest.tsv > docs/evidence/full_size/authors_counts.tsv
Standard library only.
"""
import csv
import io
import re
import sys
import time
import urllib.request
from collections import defaultdict

BASE = "http://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp"


def fetch(url):
    # EBI refuses bursts of connections: pace requests and back off on refusal
    for attempt in range(8):
        time.sleep(0.5)
        try:
            with urllib.request.urlopen(url, timeout=120) as r:
                return r.read().decode()
        except Exception:  # noqa: BLE001 - retry any network error
            if attempt == 7:
                raise
            time.sleep(10 * 2**min(attempt, 4))
    return ""


def main(manifest):
    rows = list(csv.DictReader(open(manifest), delimiter="\t"))
    by_tp = defaultdict(list)
    for r in rows:
        by_tp[(r["dataset"], r["timepoint"])].append(r)

    results = {}
    for dataset in sorted({r["dataset"] for r in rows}):
        text = fetch(f"{BASE}/{dataset}/%233_Results/Result_{dataset}_RNA_TMR_total.csv")
        results[dataset] = list(csv.DictReader(io.StringIO(text)))

    out = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    out.writerow(["image_id", "image_name", "dataset", "timepoint", "n_cells", "stl1_tmr_total", "status"])
    for (dataset, tp), imgs in sorted(by_tp.items()):
        imgs.sort(key=lambda r: int(re.search(r"_im(\d+)$", r["image_name"]).group(1)))
        column = [c[tp] for c in results[dataset]]
        values = [float(v) for v in column if v not in ("", "NaN", "nan")]
        ncells = []
        for r in imgs:
            info = fetch(f"{BASE}/{dataset}/%232_Analyzed_images/M_Lab_{r['image_name']}_CellInfo.csv")
            ncells.append(max(len(info.strip().splitlines()) - 1, 0))
        ok = sum(ncells) == len(values)
        start = 0
        for r, n in zip(imgs, ncells):
            block = values[start : start + n]
            start += n
            total = f"{sum(block):g}" if ok else ""
            out.writerow([r["image_id"], r["image_name"], dataset, tp, n, total, "ok" if ok else "cells_mismatch"])
            sys.stdout.flush()


if __name__ == "__main__":
    main(sys.argv[1])
