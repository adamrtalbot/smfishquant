#!/usr/bin/env bash
# Make the independent expected outputs in tests/data/expected/ from the committed fixtures,
# with the Galaxy tools' own scripts (tests/data/make_expected/galaxy/, pinned commits) run in
# conda environments built from each tool XML's requirements (tests/data/make_expected/envs/).
#
# Usage: bash tests/data/make_expected.sh
#
# Needs micromamba (or mamba/conda) and network access to conda-forge/bioconda the first time.
# Environments are cached in ${SMF_ENV_ROOT:-$HOME/.cache/smfishquant/galaxy-envs}, keyed by the
# md5 of their lock file. Reads only tests/data/fixture.ome.zarr and tests/data/4496770_TMR_z10.tif.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENVS="$HERE/make_expected/envs"
GAL="$HERE/make_expected/galaxy"
OUT="$HERE/expected"
ENV_ROOT="${SMF_ENV_ROOT:-$HOME/.cache/smfishquant/galaxy-envs}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if command -v micromamba >/dev/null; then CONDA=micromamba
elif command -v mamba >/dev/null; then CONDA=mamba
elif command -v conda >/dev/null; then CONDA=conda
else echo "micromamba, mamba or conda is required" >&2; exit 1; fi

# Create (once) and print the prefix of the environment for one lock file
env_prefix() {
    local name=$1 lock="$ENVS/$1.lock.txt" prefix
    prefix="$ENV_ROOT/$name-$(md5sum "$lock" | cut -c1-12)"
    if [[ ! -x "$prefix/bin/python" ]]; then
        echo "Creating environment $name in $prefix" >&2
        "$CONDA" create -y -q -p "$prefix" --file "$lock" >&2
    fi
    echo "$prefix"
}

PREP=$(env_prefix prep)
CLAHE=$(env_prefix clahe)
SPOT=$(env_prefix spot)
P2L=$(env_prefix points2label)
OVL=$(env_prefix overlay)

# Galaxy runs tools without user site-packages; do the same.
export PYTHONNOUSERSITE=1 PYTHONHASHSEED=0

rm -rf "$OUT"
mkdir -p "$OUT"

# 1. Raw planes from the fixture: TMR z=10 (0-based) and the numpy maximum over all z of TMR
# (kept in expected/), then TMR z=11 and CY5 z=10, z=11 and max (tutorial spot tables only; the
# raw planes stay in $TMP).
"$PREP/bin/python" -I - "$HERE/fixture.ome.zarr" "$OUT" "$TMP" <<'PY'
import sys
import numpy as np
import tifffile
import zarr
src, out, tmp = sys.argv[1], sys.argv[2], sys.argv[3]
g = zarr.open_group(src, mode="r")
labels = [c["label"] for c in g.attrs["omero"]["channels"]]
c = labels.index("5-TMR")
stack = g["0"][c]                     # (z, y, x) uint16
assert stack.dtype == np.uint16 and stack.ndim == 3
tifffile.imwrite(f"{out}/fixture_TMR_z10_raw.tif", stack[10], metadata=None)
tifffile.imwrite(f"{out}/fixture_TMR_max_raw.tif", stack.max(axis=0), metadata=None)
tifffile.imwrite(f"{tmp}/fixture_TMR_z11_raw.tif", stack[11], metadata=None)
cy5 = g["0"][labels.index("3-CY5")]
assert cy5.dtype == np.uint16 and cy5.ndim == 3
tifffile.imwrite(f"{tmp}/fixture_CY5_z10_raw.tif", cy5[10], metadata=None)
tifffile.imwrite(f"{tmp}/fixture_CY5_z11_raw.tif", cy5[11], metadata=None)
tifffile.imwrite(f"{tmp}/fixture_CY5_max_raw.tif", cy5.max(axis=0), metadata=None)
PY

# Galaxy steps for one plane. Arguments mirror each tool XML <command> with the GTN parameters.
#   $1 prefix of outputs, $2 raw plane TIFF, $3 width, $4 height, $5 1 to keep CLAHE image,
#   $6 "tutorial" to write only the tutorial-value spot table (default: tutorial and workflow)
run_galaxy() {
    local pre=$1 raw=$2 w=$3 h=$4 keep_clahe=$5 only=${6:-} clahe
    if [[ $keep_clahe == 1 ]]; then clahe="${pre}_clahe.tif"; else clahe="$TMP/$(basename "$pre")_clahe.tif"; fi

    # 2d_histogram_equalization 0.18.1+galaxy0, h_type=clahe
    "$CLAHE/bin/python" "$GAL/2d_histogram_equalization/histogram_equalization.py" "$raw" "$clahe" clahe

    # spot_detection_2d 0.1+galaxy0: frame_1st 1, frame_end 0, LoG, scale 1-2, relative threshold 0
    #   tutorial: absolute threshold 0.25, boundary 10 (pipeline default)
    #   workflow: absolute threshold 0.05, boundary 5 (2025_2D_spot_detection.ga)
    "$SPOT/bin/python" "$GAL/spot_detection_2d/spot_detection_2d.py" "$clahe" "${pre}_spots_tutorial.tsv" 1 0 LoG 1.0 2.0 0.25 0.0 10
    if [[ $only != tutorial ]]; then
        "$SPOT/bin/python" "$GAL/spot_detection_2d/spot_detection_2d.py" "$clahe" "${pre}_spots_workflow.tsv" 1 0 LoG 1.0 2.0 0.05 0.0 5
    fi

    if [[ $keep_clahe == 1 ]]; then
        for set in tutorial workflow; do
            # No detections: spot_detection_2d writes an empty table without a header, and
            # points2labelimage 0.4+galaxy0 then fails (pandas EmptyDataError), as it would in Galaxy.
            # No label image or overlay exists for that case (TMR max projection, tutorial values).
            if [[ $(wc -l < "${pre}_spots_${set}.tsv") -lt 2 ]]; then
                echo "No spots in ${pre}_spots_${set}.tsv: no label image or overlay" >&2
                continue
            fi
            # points2labelimage 0.4+galaxy0: shape of the plane, header row, no XY swap, not binary
            "$P2L/bin/python" "$GAL/points2labelimage/points2label.py" "${pre}_spots_${set}.tsv" "${pre}_labels_${set}.tif" "$w" "$h" --has_header True
            # overlay_images 0.0.4+galaxy4: seg_contour on the CLAHE image, thickness 2, red, no labels
            (cd "$GAL/overlay_images" && "$OVL/bin/python" overlay_images.py "$clahe" "${pre}_labels_${set}.tif" "${pre}_overlay_${set}.png" \
                --method seg_contour --thickness 2 --color '#ff0000' --label_color '#ffff00')
        done
    fi
}

# The seven planes are independent; run them in parallel. The 4496770 workflow-set spot table
# alone takes ~4.5 min, because the Galaxy script computes a full-plane distance transform per spot.
# 4496770 TMR z=10 full plane: spot TSVs only; the CLAHE image is recorded by shape, dtype and md5.
run_galaxy "$OUT/4496770" "$HERE/4496770_TMR_z10.tif" 2048 2048 0 & pid_70=$!
run_galaxy "$OUT/fixture_TMR_z10" "$OUT/fixture_TMR_z10_raw.tif" 256 256 1 & pid_z10=$!
run_galaxy "$OUT/fixture_TMR_max" "$OUT/fixture_TMR_max_raw.tif" 256 256 1 & pid_max=$!
for plane in TMR_z11 CY5_z10 CY5_z11 CY5_max; do
    run_galaxy "$OUT/fixture_$plane" "$TMP/fixture_${plane}_raw.tif" 256 256 0 tutorial &
    pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
wait $pid_z10
wait $pid_max
wait $pid_70
"$CLAHE/bin/python" -I - "$TMP/4496770_clahe.tif" "$OUT/4496770_clahe.json" <<'PY'
import hashlib, json, sys
import numpy as np
import tifffile
a = tifffile.imread(sys.argv[1])
rec = {
    "source": "tests/data/4496770_TMR_z10.tif",
    "tool": "2d_histogram_equalization 0.18.1+galaxy0 (h_type clahe)",
    "shape": list(a.shape),
    "dtype": str(a.dtype),
    "md5_c_order_bytes": hashlib.md5(np.ascontiguousarray(a).tobytes()).hexdigest(),
}
with open(sys.argv[2], "w") as fh:
    json.dump(rec, fh, indent=2)
    fh.write("\n")
PY

# Spot counts (rows after the header) for each spot table
(
    printf 'file\tspots\n'
    for f in "$OUT"/*_spots_*.tsv; do
        n=$(($(wc -l < "$f") - 1)); [[ $n -lt 0 ]] && n=0
        printf '%s\t%s\n' "$(basename "$f")" "$n"
    done
) > "$OUT/spot_counts.tsv"
cat "$OUT/spot_counts.tsv"
