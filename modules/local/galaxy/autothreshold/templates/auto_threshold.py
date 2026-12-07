#!/usr/bin/env python3
# Vendored from the Galaxy tool 2d_auto_threshold 0.18.1+galaxy3
# Source: https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/tools/2d_auto_threshold/auto_threshold.py (vendored copy: tests/data/make_expected/galaxy/2d_auto_threshold)
# Licence: MIT, Copyright 2017-2024 Biomedical Computer Vision Group, Heidelberg University
# (see LICENSE.md in this module)
# The Galaxy code below is unmodified except:
#  - the entry point: argparse is replaced by Nextflow template variables (input plane, output path,
#    method otsu, no inversion) and versions.yml is written at the end;
#  - ADDED ARGUMENT 1: offset comes from task.ext.threshold_offset (default 0, as Galaxy's offset);
#  - ADDED ARGUMENT 2: the 'otsu' method passes nbins=task.ext.otsu_nbins (default 256, skimage's own
#    default), so with defaults the result is identical to Galaxy's.
import giatools.io
import numpy as np
import skimage
import skimage.filters
import skimage.util
import tifffile

otsu_nbins = int("${task.ext.otsu_nbins ?: 256}")  # ADDED ARGUMENT 2

th_methods = {
    'manual': lambda thres, **kwargs: thres,

    'otsu': lambda img_raw, **kwargs: skimage.filters.threshold_otsu(img_raw, nbins=otsu_nbins),
    'li': lambda img_raw, **kwargs: skimage.filters.threshold_li(img_raw),
    'yen': lambda img_raw, **kwargs: skimage.filters.threshold_yen(img_raw),
    'isodata': lambda img_raw, **kwargs: skimage.filters.threshold_isodata(img_raw),

    'loc_gaussian': lambda img_raw, bz, **kwargs: skimage.filters.threshold_local(img_raw, bz, method='gaussian'),
    'loc_median': lambda img_raw, bz, **kwargs: skimage.filters.threshold_local(img_raw, bz, method='median'),
    'loc_mean': lambda img_raw, bz, **kwargs: skimage.filters.threshold_local(img_raw, bz, method='mean')
}


def do_thresholding(in_fn, out_fn, th_method, block_size, offset, threshold, invert_output=False):
    img = giatools.io.imread(in_fn)
    img = np.squeeze(img)
    assert img.ndim == 2

    th = offset + th_methods[th_method](img_raw=img, bz=block_size, thres=threshold)
    res = img > th
    if invert_output:
        res = np.logical_not(res)

    tifffile.imwrite(out_fn, skimage.util.img_as_ubyte(res))


if __name__ == "__main__":
    offset = float("${task.ext.threshold_offset ?: 0}")  # ADDED ARGUMENT 1
    do_thresholding("${plane}", "${task.ext.prefix ?: meta.id}.tif", "otsu", 5, offset, 0.0, False)

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy 2d_auto_threshold: 0.18.1+galaxy3\\n")
        fh.write(f"    scikit-image: {skimage.__version__}\\n")
