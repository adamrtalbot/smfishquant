#!/usr/bin/env python3
# Vendored from the Galaxy tool 2d_feature_extraction 0.18.1+galaxy0
# Source: https://github.com/BMCV/galaxy-image-analysis/blob/f2f372c6865096092d729c9ed9b8ac6af23e68f7/tools/2d_feature_extraction/2d_feature_extraction.py
# Licence: MIT, Copyright (c) 2016-2022 Biomedical Computer Vision Group, Heidelberg University (see LICENSE.md)
# Unmodified except: argparse is replaced by Nextflow template variables with the workflow's fixed flags
# (--mean_intensity --area --perimeter --major_axis_length --label, raw image as intensity image),
# and versions.yml is written at the end.
import giatools.io
import numpy as np
import pandas as pd
import skimage
import skimage.measure

if __name__ == '__main__':
    label_file = "${labels}"
    out_file = "${task.ext.prefix ?: meta.id}.features.tsv"
    raw_image = giatools.io.imread("${raw_plane}")
    raw_label_image = giatools.io.imread(label_file)

    df = pd.DataFrame()
    regions = skimage.measure.regionprops(raw_label_image, intensity_image=raw_image)
    df['it'] = np.arange(len(regions))
    df['label'] = df['it'].map(lambda ait: regions[ait].label)
    df['mean_intensity'] = df['it'].map(lambda ait: regions[ait].mean_intensity)
    df['area'] = df['it'].map(lambda ait: regions[ait].area)
    df['perimeter'] = df['it'].map(lambda ait: regions[ait].perimeter)
    df['major_axis_length'] = df['it'].map(lambda ait: regions[ait].major_axis_length)
    del df['it']
    df.to_csv(out_file, sep='\\t', lineterminator='\\n', index=False)

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy 2d_feature_extraction: 0.18.1+galaxy0\\n")
        fh.write(f"    scikit-image: {skimage.__version__}\\n")
        fh.write(f"    pandas: {pd.__version__}\\n")
