#!/usr/bin/env python3
# Vendored from the Galaxy tool spot_detection_2d 0.1+galaxy0
# Source: https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/tools/spot_detection_2d/spot_detection_2d.py
# Licence: MIT, Copyright (c) 2016-2022 Biomedical Computer Vision Group, Heidelberg University
# Nextflow template: the Galaxy code is verbatim except the entry point (argparse replaced by template
# variables, plus versions.yml) and `\t` written as `\\t` so the rendered script holds `\t`.
"""
Copyright 2021-2022 Biomedical Computer Vision Group, Heidelberg University.
Authors:
- Qi Gao (qi.gao@bioquant.uni-heidelberg.de)
- Leonid Kostrykin (leonid.kostrykin@bioquant.uni-heidelberg.de)

Distributed under the MIT license.
See file LICENSE for detail or copy at https://opensource.org/licenses/MIT
"""

import argparse

import giatools.io
import numpy as np
import pandas as pd
import scipy.ndimage as ndi
from numpy.typing import NDArray
from skimage.feature import blob_dog, blob_doh, blob_log

blob_filters = {
    'dog': blob_dog,
    'doh': blob_doh,
    'log': blob_log,
}


def mean_intensity(img: NDArray, y: int, x: int, radius: int) -> float:
    assert img.ndim == 2
    assert radius >= 0
    if radius == 0:
        return float(img[y, x])
    else:
        mask = np.ones(img.shape, bool)
        mask[y, x] = False
        mask = (ndi.distance_transform_edt(mask) <= radius)
        return img[mask].mean()


def spot_detection(
    fn_in: str,
    fn_out: str,
    frame_1st: int,
    frame_end: int,
    filter_type: str,
    min_scale: float,
    max_scale: float,
    abs_threshold: float,
    rel_threshold: float,
    boundary: int,
) -> None:

    # Load the single-channel 2-D input image (or stack thereof)
    stack = giatools.io.imread(fn_in)

    # Normalize input image so that it is a stack of images (possibly a stack of a single image)
    assert stack.ndim in (2, 3)
    if stack.ndim == 2:
        stack = stack.reshape(1, *stack.shape)

    # Slice the stack
    assert frame_1st >= 1
    assert frame_end >= 0
    stack = stack[frame_1st - 1:]
    if frame_end > 0:
        stack = stack[:-frame_end]

    # Select the blob detection filter
    assert filter_type.lower() in blob_filters.keys()
    blob_filter = blob_filters[filter_type.lower()]

    # Perform blob detection on each image of the stack
    detections = list()
    for img_idx, img in enumerate(stack):
        blobs = blob_filter(img, threshold=abs_threshold, threshold_rel=rel_threshold, min_sigma=min_scale, max_sigma=max_scale)
        for blob in blobs:
            y, x, scale = blob

            # Skip the detection if it is too close to the boundary of the image
            if y < boundary or x < boundary or y >= img.shape[0] - boundary or x >= img.shape[1] - boundary:
                continue

            # Add the detection to the list of detections
            radius = scale * np.sqrt(2) * 2
            intensity = mean_intensity(img, round(y), round(x), round(radius))
            detections.append(
                {
                    'frame': img_idx + 1,
                    'pos_x': round(x),
                    'pos_y': round(y),
                    'scale': scale,
                    'radius': radius,
                    'intensity': intensity,
                }
            )

    # Build and save dataframe
    df = pd.DataFrame.from_dict(detections)
    df.to_csv(fn_out, index=False, float_format='%.2f', sep="\\t")


if __name__ == "__main__":

    # Called as in the tool XML: all frames (1, 0), then filter, scales, thresholds, boundary.
    spot_detection(
        "${plane}", "${prefix}.tsv",
        frame_1st=1, frame_end=0,
        filter_type="${task.ext.spot_filter ?: 'LoG'}",
        min_scale=float("${task.ext.spot_scale_min != null ? task.ext.spot_scale_min : 1}"), max_scale=float("${task.ext.spot_scale_max != null ? task.ext.spot_scale_max : 2}"),
        abs_threshold=float("${task.ext.spot_abs_threshold != null ? task.ext.spot_abs_threshold : 0.25}"), rel_threshold=float("${task.ext.spot_rel_threshold != null ? task.ext.spot_rel_threshold : 0}"),
        boundary=int("${task.ext.spot_boundary != null ? task.ext.spot_boundary : 10}"),
    )

    import skimage

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy spot_detection_2d: 0.1+galaxy0\\n")
        fh.write(f"    scikit-image: {skimage.__version__}\\n")
