#!/usr/bin/env python3
"""Write assets/samplesheet_idr0047_raw.csv: one `raw` row per raw idr0047 image.

Run by a developer, not by the pipeline (runs read the committed samplesheet, so they
do not depend on the IDR API). Standard library only.

Sources (metadata only):
  - IDR's public JSON API, the list of images and the IDs that OMERO assigned on import:
    /api/v0/m/projects/<id>/datasets/ -> /api/v0/m/datasets/<id>/images/ (paginated);
    datasets ending in ' processed' hold the analysed images and are skipped
  - IDR study annotations at a pinned commit of github.com/IDR/idr0047-neuert-yeastmRNA:
    experimentA/idr0047-experimentA-annotation.csv, matched on dataset and image name as a
    cross-check; differences are printed

Columns: image_id,raw,dataset,timepoint,replicate (the pipeline's samplesheet format)
  raw        URL of the raw Micro-Manager OME-TIFF in the EBI FTP folder, over https (some
             compute environments block outbound port 80; ftp.ebi.ac.uk refuses some https
             connections, which the download retries), already URL-encoded: the pipeline does
             not encode row values, so '#' in '#1_Raw_Images' is written %23
  timepoint  from the image name, e.g. Exp1_rep1_10min_im1.tif -> 10min
  replicate  from the dataset name, e.g. Exp2_rep3 -> 3

Usage: bin/make_idr0047_samplesheet.py [OUTPUT]   (default assets/samplesheet_idr0047_raw.csv)
"""

import csv
import io
import json
import re
import sys
import urllib.request
from pathlib import Path

IDR_REPO_COMMIT = "0171413e10b4add7ad1cd1f488b24313f87f3948"
ANNOTATION_URL = (
    "https://raw.githubusercontent.com/IDR/idr0047-neuert-yeastmRNA/"
    f"{IDR_REPO_COMMIT}/experimentA/idr0047-experimentA-annotation.csv"
)
API = "https://idr.openmicroscopy.org/api/v0/m"
PROJECT_NAME = "idr0047-neuert-yeastmrna/experimentA"
RAW_BASE = "https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp"
NAME_RE = re.compile(r"^(?P<dataset>Exp\d+_rep(?P<rep>\d+))_(?P<tp>\d+min)_im\d+\.tif$")


def get(url):
    with urllib.request.urlopen(url, timeout=120) as resp:
        return resp.read()


def paged(url):
    offset = 0
    while True:
        page = json.loads(get(f"{url}?limit=500&offset={offset}"))
        yield from page["data"]
        offset += len(page["data"])
        if not page["data"] or offset >= page["meta"]["totalCount"]:
            return


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/samplesheet_idr0047_raw.csv")

    annotations = [
        row
        for row in csv.DictReader(io.StringIO(get(ANNOTATION_URL).decode("utf-8")))
        if not row["Dataset Name"].endswith(" processed")
    ]

    project = [p for p in paged(f"{API}/projects/") if p["Name"] == PROJECT_NAME]
    if len(project) != 1:
        sys.exit(f"expected one IDR project named {PROJECT_NAME}, found {len(project)}")
    ids = {}
    for ds in paged(f"{API}/projects/{project[0]['@id']}/datasets/"):
        if ds["Name"].endswith(" processed"):
            continue
        for image in paged(f"{API}/datasets/{ds['@id']}/images/"):
            key = (ds["Name"], image["Name"])
            if key in ids:
                sys.exit(f"duplicate image name in IDR dataset: {key}")
            ids[key] = image["@id"]

    # IDR is the source of the image list: 337 raw images, the same set as the EBI FTP
    # #1_Raw_Images folders. The annotation file disagrees in a few
    # rows; these are reported, and dataset/timepoint/replicate come from the image name.
    annotated = {(a["Dataset Name"], a["Image Name"]) for a in annotations}
    rows = []
    for (dataset, name), image_id in ids.items():
        m = NAME_RE.match(name)
        if not m or m["dataset"] != dataset:
            sys.exit(f"unexpected image name {name} in IDR dataset {dataset}")
        rows.append(
            [image_id, f"{RAW_BASE}/{dataset}/%231_Raw_Images/{name}", dataset, m["tp"], int(m["rep"])]
        )
    for key in sorted(set(ids) - annotated):
        print(f"in IDR, no annotation row: {'/'.join(key)}", file=sys.stderr)
    for key in sorted(annotated - set(ids)):
        print(f"annotation row, not in IDR (skipped): {'/'.join(key)}", file=sys.stderr)

    rows.sort(key=lambda r: r[0])
    with out.open("w", newline="") as fh:
        writer = csv.writer(fh, lineterminator="\n")
        writer.writerow(["image_id", "raw", "dataset", "timepoint", "replicate"])
        writer.writerows(rows)
    print(f"{out}: {len(rows)} images in {len({r[2] for r in rows})} datasets", file=sys.stderr)


if __name__ == "__main__":
    main()
