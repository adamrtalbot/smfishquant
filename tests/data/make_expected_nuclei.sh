#!/usr/bin/env bash
# Make the independent expected outputs of the WorkflowHub 1259 nuclei steps (before OMERO) in
# tests/data/expected_nuclei/ from the committed BBBC014 fixture tests/data/bbbc014/, with the
# Galaxy tools' own scripts (tests/data/make_expected/galaxy/, pinned commits) run as Galaxy runs
# them (python -I, no user site-packages) in conda environments built from each tool XML's
# requirements (tests/data/make_expected/envs/).
#
# Usage: bash tests/data/make_expected_nuclei.sh
#
# Needs micromamba (or mamba/conda) and network access to conda-forge/bioconda the first time.
# Environments are cached in ${SMF_ENV_ROOT:-$HOME/.cache/smfishquant/galaxy-envs}, keyed by the
# md5 of their lock file. Reads only tests/data/bbbc014/. Does not touch tests/data/expected/.
#
# Workflow steps (Galaxy step id, tool, version, settings from the WorkflowHub 1259 .ga):
#    3 bfconvert 6.7.0+galaxy3: ome.tiff, channel 0      -> the raw plane (asserted equal below)
#    5 2d_histogram_equalization 0.18.1+galaxy0: clahe   -> CLAHE (uint16)
#    8 ip_filter_standard 1.12.0+galaxy1: gaussian 3.0   -> Gaussian (uint16)
#   11 ip_threshold 0.18.1+galaxy3: otsu, offset 0       -> binary (uint8 0/255)
#   14 ip_binary_to_labelimage 0.5+galaxy0: cca          -> labels (uint16)
#   18 ip_2d_feature_extraction 0.18.1+galaxy0: --mean_intensity --area --perimeter
#      --major_axis_length --label, intensity image = the step 3 raw plane -> features TSV
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENVS="$HERE/make_expected/envs"
GAL="$HERE/make_expected/galaxy"
FIX="$HERE/bbbc014"
OUT="$HERE/expected_nuclei"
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
FILTER=$(env_prefix filter)
THRESH=$(env_prefix threshold)
B2L=$(env_prefix binary2label)
FEAT=$(env_prefix features)

# Galaxy runs tools without user site-packages; do the same.
export PYTHONNOUSERSITE=1 PYTHONHASHSEED=0

rm -rf "$OUT"
mkdir -p "$OUT"

# Step 3 (bfconvert, channel 0) passes the single 8-bit plane on unchanged. Read the plane the
# pipeline reads (OME-Zarr level 0, channel 'Channel 0', t 0, z 0), assert that it equals the
# TIFF pixels, and write it as the raw plane.
"$PREP/bin/python" -I - "$FIX/image85.ome.zarr" "$FIX/image85-H-01-00.tif" "$TMP/raw.tif" <<'PY'
import json
import sys
import numpy as np
import tifffile
import zarr
from zarr.storage import DirectoryStore

class NoTypesize(DirectoryStore):
    # bioformats2raw 0.12.1 writes Blosc "typesize", which numcodecs < 0.16 rejects; the chunks
    # carry their own type size, so drop it on read (as OMEZARR_READPLANE's store does).
    def __getitem__(self, key):
        v = super().__getitem__(key)
        if key.endswith(".zarray"):
            meta = json.loads(v)
            (meta.get("compressor") or {}).pop("typesize", None)
            v = json.dumps(meta).encode()
        return v

src, tif, out = sys.argv[1:4]
g = zarr.open_group(NoTypesize(src), mode="r")["0"]   # bioformats2raw series 0
labels = [c["label"] for c in g.attrs["omero"]["channels"]]
axes = [a["name"] for a in g.attrs["multiscales"][0]["axes"]]
assert axes == ["t", "c", "z", "y", "x"], axes
plane = g[g.attrs["multiscales"][0]["datasets"][0]["path"]][0, labels.index("Channel 0"), 0]
ref = tifffile.imread(tif)
assert plane.dtype == ref.dtype == np.uint8, (plane.dtype, ref.dtype)
assert plane.shape == ref.shape == (1024, 1360), (plane.shape, ref.shape)
assert np.array_equal(plane, ref), "OME-Zarr plane differs from the TIFF pixels"
print("plane check: image85.ome.zarr 'Channel 0' z 0 equals image85-H-01-00.tif", file=sys.stderr)
tifffile.imwrite(out, np.ascontiguousarray(plane), metadata=None)
PY

# Arguments mirror each tool XML <command> with the workflow's parameters.
"$CLAHE/bin/python" -I "$GAL/2d_histogram_equalization/histogram_equalization.py" "$TMP/raw.tif" "$TMP/clahe.tif" clahe
"$FILTER/bin/python" -I "$GAL/2d_simple_filter/filter_image.py" "$TMP/clahe.tif" "$TMP/gaussian.tif" gaussian 3.0
"$THRESH/bin/python" -I "$GAL/2d_auto_threshold/auto_threshold.py" "$TMP/gaussian.tif" "$TMP/otsu.tif" otsu 0 0.0 0
"$B2L/bin/python" -I "$GAL/binary2labelimage/binary2label.py" "$TMP/otsu.tif" "$TMP/labels.tif"
"$FEAT/bin/python" -I "$GAL/2d_feature_extraction/2d_feature_extraction.py" \
    --mean_intensity --area --perimeter --major_axis_length --label \
    --raw "$TMP/raw.tif" "$TMP/labels.tif" "$OUT/image85_features.tsv"

# The Otsu threshold value, as auto_threshold.py computes it (same env, same reader)
OTSU=$("$THRESH/bin/python" -I - "$TMP/gaussian.tif" "$TMP/otsu.tif" <<'PY'
import sys
import giatools.io
import numpy as np
import skimage.filters
import tifffile
img = np.squeeze(giatools.io.imread(sys.argv[1]))
th = skimage.filters.threshold_otsu(img)
assert np.array_equal(tifffile.imread(sys.argv[2]), (img > th).astype(np.uint8) * 255)
print(repr(float(th)))
PY
)

# Commit the images as lossless zlib TIFFs and record, for each, the md5 of the Galaxy output
# file and of its raw array bytes (C order), so tests can compare either.
"$PREP/bin/python" -I - "$TMP" "$OUT" "$OTSU" "$(cat "$FIX/image85_imagej_roi_count.txt")" <<'PY'
import csv
import hashlib
import json
import sys
import numpy as np
import tifffile
tmp, out, otsu, roi = sys.argv[1], sys.argv[2], float(sys.argv[3]), int(sys.argv[4])
steps = [
    ("raw", "3 bfconvert 6.7.0+galaxy3 (channel 0): OME-Zarr 'Channel 0' z 0 == TIFF", "uint8"),
    ("clahe", "5 2d_histogram_equalization 0.18.1+galaxy0 (clahe)", "uint16"),
    ("gaussian", "8 ip_filter_standard 1.12.0+galaxy1 (gaussian, sigma 3.0)", "uint16"),
    ("otsu", "11 ip_threshold 0.18.1+galaxy3 (otsu, offset 0, no invert)", "uint8"),
    ("labels", "14 ip_binary_to_labelimage 0.5+galaxy0 (cca)", "uint16"),
]
rec = {"source": "tests/data/bbbc014/image85.ome.zarr (Channel 0, z 0)", "images": {}}
for name, tool, dtype in steps:
    src = f"{tmp}/{name}.tif"
    a = tifffile.imread(src)
    assert str(a.dtype) == dtype, (name, a.dtype)
    assert a.shape == (1024, 1360), (name, a.shape)
    tifffile.imwrite(f"{out}/image85_{name}.tif", a, compression="zlib", metadata=None)
    assert np.array_equal(tifffile.imread(f"{out}/image85_{name}.tif"), a)
    rec["images"][name] = {
        "file": f"image85_{name}.tif",
        "tool": tool,
        "shape": list(a.shape),
        "dtype": dtype,
        "min": int(a.min()),
        "max": int(a.max()),
        "md5_c_order_bytes": hashlib.md5(np.ascontiguousarray(a).tobytes()).hexdigest(),
        "md5_galaxy_file": hashlib.md5(open(src, "rb").read()).hexdigest(),
    }
otsu_img = tifffile.imread(f"{tmp}/otsu.tif")
assert set(np.unique(otsu_img)) <= {0, 255}
labels = tifffile.imread(f"{tmp}/labels.tif")
ids = np.unique(labels[labels > 0])
assert np.array_equal(ids, np.arange(1, len(ids) + 1)), "labels are not 1..n"
with open(f"{out}/image85_features.tsv") as fh:
    rows = list(csv.DictReader(fh, delimiter="\t"))
assert [int(r["label"]) for r in rows] == ids.tolist(), "features: not one row per label"
rec["otsu_threshold"] = otsu
rec["objects"] = len(ids)
rec["imagej_roi_count"] = roi
with open(f"{out}/image85_summary.json", "w") as fh:
    json.dump(rec, fh, indent=2)
    fh.write("\n")
print(f"otsu_threshold {otsu}  objects {len(ids)}  imagej_roi_count {roi}", file=sys.stderr)
PY

# Float32 crop of the Gaussian image, the input of the GALAXY_AUTOTHRESHOLD otsu_nbins test. skimage's
# threshold_otsu uses nbins only for float images (integer images use their exact histogram), so a
# float input is needed to show that otsu_nbins takes effect. Top-left 512x512 pixels, divided by 65535.
# (Pixel values are reproduced exactly; the TIFF bytes can differ with the tifffile version.)
"$PREP/bin/python" -I - "$OUT" <<'PY'
import sys
import numpy as np
import tifffile
out = sys.argv[1]
g = tifffile.imread(f"{out}/image85_gaussian.tif")
crop = (g[:512, :512].astype(np.float32) / np.float32(65535)).astype(np.float32)
tifffile.imwrite(f"{out}/image85_gaussian_crop_f32.tif", crop, metadata=None)
PY
