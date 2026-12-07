#!/usr/bin/env python3
# Vendored from the Galaxy tool 2d_simple_filter 1.12.0+galaxy1
# Source: https://github.com/BMCV/galaxy-image-analysis/blob/60a63e8/tools/2d_simple_filter/filter_image.py
# Licence: MIT, Copyright (c) 2016-2022 Biomedical Computer Vision Group, Heidelberg University
# The Galaxy code below is unmodified except the entry point: argparse is replaced by Nextflow template
# variables (input plane, output path, filter=gaussian, sigma) and versions.yml is written at the end.
import giatools.io
import scipy
import scipy.ndimage as ndi
import skimage.io
import skimage.util
from skimage.morphology import disk


filters = {
    'gaussian': lambda im, sigma: ndi.gaussian_filter(im, sigma),
    'median': lambda im, radius: ndi.median_filter(im, footprint=disk(radius)),
    'prewitt_h': lambda im, *args: ndi.prewitt(im, axis=1),
    'prewitt_v': lambda im, *args: ndi.prewitt(im, axis=0),
    'sobel_h': lambda im, *args: ndi.sobel(im, axis=1),
    'sobel_v': lambda im, *args: ndi.sobel(im, axis=0),
}

if __name__ == "__main__":
    input_name = "${plane}"
    output_name = "${task.ext.prefix ?: meta.id}.tif"
    filter_name = "gaussian"
    size = float("${task.ext.sigma ?: 3.0}")

    im = giatools.io.imread(input_name)
    res = filters[filter_name](im, size)
    skimage.io.imsave(output_name, res, plugin='tifffile')

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy 2d_simple_filter: 1.12.0+galaxy1\\n")
        fh.write(f"    scipy: {scipy.__version__}\\n")
