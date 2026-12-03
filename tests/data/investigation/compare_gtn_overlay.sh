#!/usr/bin/env bash
# Evidence for docs/verification.md: compare Galaxy's own workflow-test overlay of IDR 4496770
# (GTN training-material, workflow values: abs threshold 0.05, boundary 5, contour thickness 2)
# with the overlay the vendored Galaxy scripts make from tests/data/4496770_TMR_z10.tif.
# Run after tests/data/make_expected.sh (uses its cached envs). Takes ~8 minutes (points2labelimage
# on 1076 spots at 2048x2048). Writes only to a temporary folder.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAL="$HERE/make_expected/galaxy"; ENVS="$HERE/make_expected/envs"
ENV_ROOT="${SMF_ENV_ROOT:-$HOME/.cache/smfishquant/galaxy-envs}"
pfx() { echo "$ENV_ROOT/$1-$(md5sum "$ENVS/$1.lock.txt" | cut -c1-12)"; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
GTN=https://raw.githubusercontent.com/galaxyproject/training-material/9bd87161112dc201885641feff778fdfea178beb/topics/imaging/tutorials/2D-spot-detection/workflows/test-data/out_png_Exp1_rep1_10min_im1__4496770__0__0__2048__2048.png
curl -sSL -o "$T/gtn.png" "$GTN"
"$(pfx clahe)/bin/python" "$GAL/2d_histogram_equalization/histogram_equalization.py" "$HERE/4496770_TMR_z10.tif" "$T/clahe.tif" clahe
"$(pfx points2label)/bin/python" "$GAL/points2labelimage/points2label.py" "$HERE/expected/4496770_spots_workflow.tsv" "$T/labels.tif" 2048 2048 --has_header True
"$(pfx overlay)/bin/python" "$GAL/overlay_images/overlay_images.py" "$T/clahe.tif" "$T/labels.tif" "$T/ours.png" \
    --method seg_contour --thickness 2 --color '#ff0000' --label_color '#ffff00'
"$(pfx overlay)/bin/python" -I - "$T/ours.png" "$T/gtn.png" <<'PY'
import sys
import numpy as np
import scipy.ndimage as ndi
from PIL import Image
a = np.asarray(Image.open(sys.argv[1]).convert('RGB'))
g = np.asarray(Image.open(sys.argv[2]).convert('RGB'))
red = lambda x: (x[..., 0] == 255) & (x[..., 1] == 0) & (x[..., 2] == 0)
print('shape ours/gtn:', a.shape, g.shape)
print('red pixels ours/gtn:', int(red(a).sum()), int(red(g).sum()))
print('red components ours/gtn:', ndi.label(red(a))[1], ndi.label(red(g))[1])
print('red masks identical:', bool(np.array_equal(red(a), red(g))))
print('distinct colours in gtn png:', len(np.unique(g.reshape(-1, 3), axis=0)))
PY
