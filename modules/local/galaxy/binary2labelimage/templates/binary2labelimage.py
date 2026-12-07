#!/usr/bin/env python3
# Galaxy tool binary2labelimage 0.5+galaxy0 (BMCV/galaxy-image-analysis, commit f2f372c,
# tools/binary2labelimage/binary2label.py), mode cca: `label(imread(f) > 0)`, converted to uint16.
# Added: optional minimum object size (task.ext.min_size, 0 = off as in Galaxy), connectivity
# (task.ext.connectivity, 2 = skimage default) and a standalone NGFF 0.4 label OME-Zarr.
import importlib.metadata as md

import numpy as np
import skimage.morphology
import tifffile
import zarr
from ome_zarr.io import parse_url
from ome_zarr.reader import Reader
from skimage.measure import label


def main():
    binary_file = "${binary}"
    prefix = "${task.ext.prefix ?: meta.id}"
    connectivity = int("${task.ext.connectivity ?: 2}")
    min_size = int("${task.ext.min_size ?: 0}")
    source = {
        "url": "${meta.source_url ?: ''}",
        "image_id": "${meta.image_id ?: ''}",
        "channel": "${meta.channel ?: ''}",
        "z": "${meta.z != null ? meta.z : ''}",
    }
    pixel_size = [float(v) for v in "${meta.pixel_size ?: ''}".split(",") if v]

    mask = tifffile.imread(binary_file) > 0
    assert mask.ndim == 2, f"The input must be a 2D image, got shape {mask.shape}"
    if min_size > 0:
        mask = skimage.morphology.remove_small_objects(mask, min_size=min_size, connectivity=connectivity)
    labels = label(mask, connectivity=connectivity)
    assert labels.max() <= np.iinfo(np.uint16).max, "more than 65535 objects do not fit uint16"
    labels = labels.astype(np.uint16)

    tif = f"{prefix}.labels.tif"
    tifffile.imwrite(tif, labels)

    # Standalone NGFF 0.4 label image (axes yx) that records its source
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
    assert nodes[0].data[0].shape == labels.shape, nodes[0].data[0].shape

    with open("versions.yml", "w") as fh:
        fh.write('"${task.process}":\\n')
        fh.write("    galaxy-binary2labelimage: 0.5+galaxy0\\n")
        fh.write(f"    zarr: {md.version('zarr')}\\n")
        fh.write(f"    ome-zarr: {md.version('ome-zarr')}\\n")


if __name__ == "__main__":
    main()
