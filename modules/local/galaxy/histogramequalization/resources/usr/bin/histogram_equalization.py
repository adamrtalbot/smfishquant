#!/usr/bin/env python
# Vendored from the Galaxy tool 2d_histogram_equalization 0.18.1+galaxy0
# Source: https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/tools/2d_histogram_equalization/histogram_equalization.py
# Licence: MIT, Copyright (c) 2016-2022 Biomedical Computer Vision Group, Heidelberg University
# (https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/LICENSE.md)
# The code below is unmodified.
import argparse
import sys

import giatools.io
import skimage.exposure
import skimage.io
import skimage.util

hOptions = {
    'default': lambda img_raw: skimage.exposure.equalize_hist(img_raw),
    'clahe': lambda img_raw: skimage.exposure.equalize_adapthist(img_raw)
}

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description='Histogram equalization')
    parser.add_argument('input_file', type=argparse.FileType('r'), default=sys.stdin, help='input file')
    parser.add_argument('out_file', type=argparse.FileType('w'), default=sys.stdin, help='out file (TIFF)')
    parser.add_argument('h_type', choices=hOptions.keys(), help='histogram equalization method')
    args = parser.parse_args()

    img_in = giatools.io.imread(args.input_file.name)
    res = hOptions[args.h_type](img_in)
    res = skimage.util.img_as_uint(res)
    skimage.io.imsave(args.out_file.name, res, plugin="tifffile")
