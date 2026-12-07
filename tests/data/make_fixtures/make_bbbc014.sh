#!/usr/bin/env bash
# Make the BBBC014 nuclei fixtures in tests/data/bbbc014/ from Zenodo record 14205500
# (CC BY 4.0, the WorkflowHub 1259 test images; pixels identical to BBBC014 'Channel 2-01-H-01-00.Bmp').
#
# Usage: bash tests/data/make_fixtures/make_bbbc014.sh
#
# Needs curl and docker. Writes:
#   bbbc014/image85-H-01-00.tif          the Zenodo file, unchanged (md5 checked)
#   bbbc014/image85.ome.zarr             bioformats2raw 0.12.1 output (byte-reproducible)
#   bbbc014/image85_imagej_roi_count.txt number of ImageJ ROIs in the published image85-H-01-00.tif.tabular
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$HERE/bbbc014"
ZENODO=https://zenodo.org/records/14205500/files
B2R=community.wave.seqera.io/library/bioformats2raw:0.12.1--503439f3c2940fe1
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fetch() {  # $1 file name, $2 md5 from the Zenodo record
    curl -sSfL --retry 3 -o "$TMP/$1" "$ZENODO/$1"
    echo "$2  $TMP/$1" | md5sum -c --quiet -
}
fetch image85-H-01-00.tif aa63196d371c8f20a703bd4eeef5be58
fetch image85-H-01-00.tif.tabular 78463431f467658c47a860f92e512b6c

mkdir -p "$OUT"
cp "$TMP/image85-H-01-00.tif" "$OUT/image85-H-01-00.tif"

# One ImageJ ROI (Analyze Particles object) per line after the header
echo $(($(wc -l < "$TMP/image85-H-01-00.tif.tabular") - 1)) > "$OUT/image85_imagej_roi_count.txt"

rm -rf "$OUT/image85.ome.zarr"
mkdir -p "$TMP/b2r"
cp "$TMP/image85-H-01-00.tif" "$TMP/b2r/"
docker run --rm -u "$(id -u):$(id -g)" -v "$TMP/b2r:/w" -w /w "$B2R" \
    bioformats2raw /w/image85-H-01-00.tif /w/image85.ome.zarr
mv "$TMP/b2r/image85.ome.zarr" "$OUT/image85.ome.zarr"
