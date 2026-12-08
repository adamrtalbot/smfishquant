#!/usr/bin/env python3
# Galaxy tool points2labelimage 0.4+galaxy0 (BMCV/galaxy-image-analysis, commit
# f2f372c6865096092d729c9ed9b8ac6af23e68f7, tools/points2labelimage/points2label.py, MIT):
# `rasterize` is copied verbatim; only the command line and the OME-Zarr writer below are new.
# Run with: has_header=True, swap_xy=False, binary=False, shape taken from the input plane.
import argparse
import os
import warnings

import giatools.pandas
import numpy as np
import pandas as pd
import scipy.ndimage as ndi
import skimage.io
import skimage.segmentation


def rasterize(point_file, out_file, shape, has_header=False, swap_xy=False, bg_value=0, fg_value=None):

    img = np.full(shape, dtype=np.uint16, fill_value=bg_value)
    if os.path.exists(point_file) and os.path.getsize(point_file) > 0:

        # Read the tabular file with information from the header
        if has_header:
            df = pd.read_csv(point_file, delimiter='\t')

            pos_x_column = giatools.pandas.find_column(df, ['pos_x', 'POS_X'])
            pos_y_column = giatools.pandas.find_column(df, ['pos_y', 'POS_Y'])
            pos_x_list = df[pos_x_column].round().astype(int)
            pos_y_list = df[pos_y_column].round().astype(int)
            assert len(pos_x_list) == len(pos_y_list)

            try:
                radius_column = giatools.pandas.find_column(df, ['radius', 'RADIUS'])
                radius_list = df[radius_column]
                assert len(pos_x_list) == len(radius_list)
            except KeyError:
                radius_list = [0] * len(pos_x_list)

            try:
                label_column = giatools.pandas.find_column(df, ['label', 'LABEL'])
                label_list = df[label_column]
                assert len(pos_x_list) == len(label_list)
            except KeyError:
                label_list = list(range(1, len(pos_x_list) + 1))

        # Read the tabular file without header
        else:
            df = pd.read_csv(point_file, header=None, delimiter='\t')
            pos_x_list = df[0].round().astype(int)
            pos_y_list = df[1].round().astype(int)
            assert len(pos_x_list) == len(pos_y_list)
            radius_list = [0] * len(pos_x_list)
            label_list = list(range(1, len(pos_x_list) + 1))

        # Optionally swap the coordinates
        if swap_xy:
            pos_x_list, pos_y_list = pos_y_list, pos_x_list

        # Perform the rasterization
        for y, x, radius, label in zip(pos_y_list, pos_x_list, radius_list, label_list):
            if fg_value is not None:
                label = fg_value

            if y < 0 or x < 0 or y >= shape[0] or x >= shape[1]:
                raise IndexError(f'The point x={x}, y={y} exceeds the bounds of the image (width: {shape[1]}, height: {shape[0]})')

            # Rasterize circle and distribute overlapping image area
            if radius > 0:
                mask = np.ones(shape, dtype=bool)
                mask[y, x] = False
                mask = (ndi.distance_transform_edt(mask) <= radius)

                # Compute the overlap (pretend there is none if the rasterization is binary)
                if fg_value is None:
                    overlap = np.logical_and(img > 0, mask)
                else:
                    overlap = np.zeros(shape, dtype=bool)

                # Rasterize the part of the circle which is disjoint from other foreground.
                #
                # In the current implementation, the result depends on the order of the rasterized circles if somewhere
                # more than two circles overlap. This is probably negligable for most applications. To achieve results
                # that are invariant to the order, first all circles would need to be rasterized independently, and
                # then blended together. This, however, would either strongly increase the memory consumption, or
                # require a more complex implementation which exploits the sparsity of the rasterized masks.
                #
                disjoint_mask = np.logical_xor(mask, overlap)
                if disjoint_mask.any():
                    img[disjoint_mask] = label

                    # Distribute the remaining part of the circle
                    if overlap.any():
                        dist = ndi.distance_transform_edt(overlap)
                        foreground = (img > 0)
                        img[overlap] = 0
                        img = skimage.segmentation.watershed(dist, img, mask=foreground)

            # Rasterize point (there is no overlapping area to be distributed)
            else:
                img[y, x] = label

    else:
        raise Exception("{} is empty or does not exist.".format(point_file))  # appropriate built-in error?

    with warnings.catch_warnings():
        warnings.simplefilter("ignore")
        skimage.io.imsave(out_file, img, plugin='tifffile')  # otherwise we get problems with the .dat extension




import importlib.metadata as md

import tifffile
import zarr
from ome_zarr.io import parse_url
from ome_zarr.reader import Reader


def main():
    spots, plane = "${spots}", "${plane}"
    prefix = "${task.ext.prefix ?: meta.id}"
    # Provenance of the plane, recorded in the label image's .zattrs under `smfishquant:source`
    source = {
        "url": "${meta.source_url ?: ''}",
        "image_id": "${meta.image_id ?: ''}",
        "channel": "${meta.channel ?: ''}",
        "z": "${meta.z != null ? meta.z : ''}",
        "t": "${meta.t != null ? meta.t : ''}",
    }
    # "y,x" physical pixel size of the source, if it has one
    pixel_size = [float(v) for v in "${meta.pixel_size ?: ''}".split(",") if v]

    # Shape of the label image: that of the input plane (Galaxy uses a fixed 2048 x 2048)
    shape = tifffile.imread(plane).shape
    assert len(shape) == 2, f"The input plane must be 2D, got shape {shape}"

    tif = f"{prefix}.labels.tif"
    rasterize(spots, tif, shape, has_header=True, swap_xy=False, fg_value=None)

    # Standalone NGFF 0.4 label image (axes yx) that records its source
    labels = tifffile.imread(tif)
    assert labels.shape == shape and labels.dtype == np.uint16
    root = zarr.open_group(f"{prefix}.labels.ome.zarr", mode="w")
    # one uncompressed chunk, so that the chunk file holds the raw little-endian pixels
    root.create_dataset("0", data=labels, chunks=labels.shape, dtype="<u2", compressor=None, overwrite=True)
    axes = [{"name": "y", "type": "space"}, {"name": "x", "type": "space"}]
    scale = pixel_size if len(pixel_size) == 2 else [1.0, 1.0]
    root.attrs.update({
        "multiscales": [{
            "version": "0.4",
            "name": prefix,
            "axes": axes,
            "datasets": [{"path": "0", "coordinateTransformations": [{"type": "scale", "scale": scale}]}],
        }],
        "image-label": {"version": "0.4"},
        "smfishquant:source": source,
    })

    # NGFF 0.4 check with ome-zarr: the result must parse as a Label image node
    nodes = list(Reader(parse_url(f"{prefix}.labels.ome.zarr"))())
    specs = {type(s).__name__ for s in nodes[0].specs}
    assert {"Label", "Multiscales"} <= specs, f"ome-zarr did not read a label image: {specs}"
    assert nodes[0].data[0].shape == shape, nodes[0].data[0].shape

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy-points2labelimage: 0.4+galaxy0\\n")
        fh.write(f"    zarr: {md.version('zarr')}\\n")
        fh.write(f"    ome-zarr: {md.version('ome-zarr')}\\n")


if __name__ == "__main__":
    main()
