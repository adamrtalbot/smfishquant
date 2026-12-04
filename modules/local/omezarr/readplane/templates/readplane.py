#!/usr/bin/env python3
"""Read one channel of an OME-Zarr (level 0) as one z-plane or a max projection over z.

Only the metadata keys and the chunks of the selected plane(s) are fetched. Every
fetch goes through CountingStore, which calls the fsspec filesystem directly and
records the key and the number of bytes the filesystem returned (stored, i.e.
compressed, size). Values below are filled in by Nextflow's template engine.
"""

import json
import os
import re
import sys
from collections.abc import MutableMapping

import fsspec
import numpy as np
import tifffile
import zarr

ZARR_URL = "${zarr_url}".rstrip("/")
CHANNEL = "${channel}"
Z_RAW = "${z}"
PROJECTION = "${projection}"
PREFIX = "${prefix}"
TASK_PROCESS = "${task.process}"
ARGS = "${task.ext.args ?: ''}".split()  # e.g. --anon for anonymous s3:// (ignored for other protocols)


def fail(msg):
    sys.stderr.write(f"ERROR: {msg}\\n")
    sys.exit(1)


def drop_blosc_typesize(zarray):
    """Remove 'typesize' from a Blosc compressor config.

    bioformats2raw (JZarr) writes it, numcodecs < 0.16 (required by zarr 2.18) rejects it with
    "unexpected keyword argument 'typesize'". Decompression does not need it: every Blosc chunk
    carries its type size in its own header, so the pixels are unchanged.
    """
    meta = json.loads(zarray)
    comp = meta.get("compressor") or {}
    if comp.get("id") != "blosc" or "typesize" not in comp:
        return zarray
    del comp["typesize"]
    return json.dumps(meta).encode()


class CountingStore(MutableMapping):
    """Read-only zarr v2 store over an fsspec filesystem that logs every fetch."""

    def __init__(self, url, storage_options):
        self.fs, self.root = fsspec.core.url_to_fs(url, **storage_options)
        self.root = self.root.rstrip("/")
        self.fetched = []  # [{"key": ..., "bytes": ...}]
        self.missing = []  # keys that were requested but do not exist

    def _path(self, key):
        return f"{self.root}/{key}"

    def __getitem__(self, key):
        try:
            data = self.fs.cat_file(self._path(key))
        except FileNotFoundError:
            self.missing.append(key)
            raise KeyError(key)
        self.fetched.append({"key": key, "bytes": len(data)})
        if key.endswith(".zarray"):
            data = drop_blosc_typesize(data)
        return data

    def __contains__(self, key):
        # zarr probes for '.zarray'/'.zgroup'; answer without downloading bodies
        return self.fs.exists(self._path(key))

    def __setitem__(self, key, value):
        raise PermissionError("read-only store")

    def __delitem__(self, key):
        raise PermissionError("read-only store")

    def __iter__(self):
        raise NotImplementedError("listing is not supported; keys are addressed directly")

    def __len__(self):
        raise NotImplementedError("listing is not supported")


def pick_channel(labels, wanted):
    """Exact label match; otherwise match the label without a leading '<digits>-' filter-block prefix."""
    if wanted in labels:
        return labels.index(wanted)
    stripped = [re.sub(r"^[0-9]+-", "", label) for label in labels]
    hits = [i for i, s in enumerate(stripped) if s == wanted]
    if len(hits) == 1:
        return hits[0]
    fail(f"channel '{wanted}' not found in omero.channels; valid labels: {', '.join(labels)}")


def main():
    if PROJECTION not in ("none", "max"):
        fail(f"projection must be 'none' or 'max', got '{PROJECTION}'")
    protocol, path = fsspec.core.split_protocol(ZARR_URL)
    if protocol in (None, "file") and not os.path.exists(path):
        # zarr_url is a val, never staged: a local path is only visible if the executor mounts it
        fail(
            f"local OME-Zarr path '{path}' does not exist inside the task. "
            "On a container engine (docker, podman, singularity, apptainer), check that --zarr_mount is true "
            "and that the path is absolute and visible on the compute node. "
            "On Kubernetes (k8s), put the OME-Zarr under k8s.storageMountPath on a PVC (k8s.storageClaimName). "
            "On cloud executors (e.g. AWS Batch), use an s3:// or https:// URL."
        )
    # anon is an s3fs option: other filesystems (https, local) reject or ignore it
    storage_options = {"anon": True} if "--anon" in ARGS and protocol in ("s3", "s3a") else {}
    store = CountingStore(ZARR_URL, storage_options)

    try:
        root_attrs = json.loads(store[".zattrs"])
    except KeyError:
        fail(f"no .zattrs at {ZARR_URL}: not an OME-Zarr image group")
    multiscales = root_attrs.get("multiscales")
    if not multiscales:
        fail(f"{ZARR_URL}/.zattrs has no 'multiscales'")
    ms = multiscales[0]
    axes = [a["name"] if isinstance(a, dict) else a for a in ms.get("axes", [])]
    if axes[-3:] != ["z", "y", "x"] or "c" not in axes:
        fail(f"expected axes [..., c, ..., z, y, x], got {axes}")
    level0 = ms["datasets"][0]
    labels = [ch.get("label", "") for ch in root_attrs.get("omero", {}).get("channels", [])]
    if not labels:
        fail(f"{ZARR_URL}/.zattrs has no omero.channels labels")
    c = pick_channel(labels, CHANNEL)

    arr = zarr.open_array(store=store, path=level0["path"], mode="r")
    shape = dict(zip(axes, arr.shape))
    nz = shape["z"]
    lead = tuple(c if ax == "c" else 0 for ax in axes[:-3])  # other leading axes (e.g. t) at 0

    if PROJECTION == "none":
        try:
            z = int(Z_RAW)
        except ValueError:
            fail(f"z must be an integer, got '{Z_RAW}'")
        if not 0 <= z < nz:
            fail(f"z={z} out of range; valid z (0-based): 0-{nz - 1}")
        plane = arr[lead + (z,)]
    else:
        z = None
        plane = arr[lead + (0,)]
        for zi in range(1, nz):
            np.maximum(plane, arr[lead + (zi,)], out=plane)

    tifffile.imwrite(f"{PREFIX}.tif", plane, photometric="minisblack")

    scale = None
    for t in level0.get("coordinateTransformations", []):
        if t.get("type") == "scale":
            scale = dict(zip(axes, t["scale"]))
    units = {a["name"]: a.get("unit", a.get("units")) for a in ms.get("axes", []) if isinstance(a, dict)}
    pixel_sizes = {ax: {"size": (scale or {}).get(ax), "unit": units.get(ax)} for ax in ("z", "y", "x")}

    chunk_keys = [f["key"] for f in store.fetched if not f["key"].split("/")[-1].startswith(".")]
    io = {
        "source_url": ZARR_URL,
        "level_path": level0["path"],
        "channel_requested": CHANNEL,
        "channel_label": labels[c],
        "channel_index": c,
        "projection": PROJECTION,
        "z": z,
        "z_base": 0,
        "source_shape": dict(zip(axes, arr.shape)),
        "source_chunks": dict(zip(axes, arr.chunks)),
        "dtype": str(plane.dtype),
        "plane_shape": list(plane.shape),
        "pixel_sizes": pixel_sizes,
        "keys_fetched": store.fetched,
        "chunk_keys": chunk_keys,
        "keys_missing": store.missing,
        "bytes_read": sum(f["bytes"] for f in store.fetched),
        "bytes_read_chunks": sum(f["bytes"] for f in store.fetched if f["key"] in chunk_keys),
    }
    with open(f"{PREFIX}.io.json", "w") as fh:
        json.dump(io, fh, indent=2)
        fh.write("\\n")

    # nf-core convention for template (non-bash) scripts: versions.yml, sent to the 'versions' topic
    with open("versions.yml", "w") as fh:
        fh.write(f'"{TASK_PROCESS}":\\n')
        fh.write(f"    python: {sys.version.split()[0]}\\n")
        for name, mod in (("zarr", zarr), ("fsspec", fsspec), ("tifffile", tifffile), ("numpy", np)):
            fh.write(f"    {name}: {mod.__version__}\\n")


if __name__ == "__main__":
    main()
