#!/usr/bin/env python3
# Vendored from the Galaxy tool 2d_histogram_equalization 0.18.1+galaxy0
# Source: https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/tools/2d_histogram_equalization/histogram_equalization.py
# Licence: MIT, Copyright (c) 2016-2022 Biomedical Computer Vision Group, Heidelberg University
# (https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/LICENSE.md)
# The Galaxy code below is unmodified except the entry point: argparse is replaced by Nextflow template
# variables (input plane, output path, h_type=clahe) and versions.yml is written at the end.
import skimage
import giatools.io
import skimage.exposure
import skimage.io
import skimage.util

hOptions = {
    'default': lambda img_raw: skimage.exposure.equalize_hist(img_raw),
    'clahe': lambda img_raw: skimage.exposure.equalize_adapthist(img_raw)
}

if __name__ == "__main__":
    input_file = "${plane}"
    out_file = "${task.ext.prefix ?: meta.id}.tif"
    h_type = "clahe"

    img_in = giatools.io.imread(input_file)
    res = hOptions[h_type](img_in)
    res = skimage.util.img_as_uint(res)
    skimage.io.imsave(out_file, res, plugin="tifffile")

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy 2d_histogram_equalization: 0.18.1+galaxy0\\n")
        fh.write(f"    scikit-image: {skimage.__version__}\\n")
