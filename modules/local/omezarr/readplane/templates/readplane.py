#!/usr/bin/env python3
"""Read one channel of an OME-Zarr (level 0) as one z-plane or a max projection over z.

Supports OME-Zarr 0.4 (Zarr v2) and 0.5 (Zarr v3, sharded or not), detected from the data:
`zarr.json` is read first, then `.zattrs`. Only the metadata keys and the chunks (or, for
sharded arrays, the shard index and the inner-chunk byte ranges) of the selected plane(s) are
fetched. Every request goes through CountingStore, a read-only zarr 3 store wrapper that never
lists and records each key, the byte range asked for and the number of bytes returned (stored,
i.e. compressed, size). Values below are filled in by Nextflow's template engine.
"""

import base64
import json
import os
import re
import sys

import fsspec
import numpy as np
import tifffile
import zarr
from zarr.abc.store import OffsetByteRequest, RangeByteRequest, Store, SuffixByteRequest
from zarr.core.buffer import default_buffer_prototype
from zarr.core.sync import sync
from zarr.storage import FsspecStore, LocalStore, WrapperStore

ZARR_URL = "${zarr_url}".rstrip("/")
# The requested image and plane, as passed in the input tuple. Base64 JSON so that any label survives quoting
# and z, t keep their types (z is null for a max projection).
REQUEST = json.loads(base64.b64decode("${groovy.json.JsonOutput.toJson([image_id: (meta.image_id ?: meta.id)?.toString(), channel: channel?.toString(), z: z, t: t, projection: projection?.toString()]).bytes.encodeBase64().toString()}").decode("utf-8"))
IMAGE_ID = REQUEST["image_id"]
CHANNEL = REQUEST["channel"]
Z_RAW = REQUEST["z"]
T_RAW = REQUEST["t"]
PROJECTION = REQUEST["projection"]
PREFIX = "${prefix}"
TASK_PROCESS = "${task.process}"
ARGS = "${task.ext.args ?: ''}".split()  # e.g. --anon for anonymous s3:// or gs:// (ignored for other protocols)

SUPPORTED_NGFF = {"0.4": 2, "0.5": 3}  # NGFF version -> Zarr format
SUPPORTED_SCHEMES = "local path, file://, http://, https://, s3://, s3a://, gs://"


def plane_text(value):
    return "null" if value is None else str(value)


def fail(msg):
    # every error names the image and the requested plane, so a failed task in a many-plane run is identifiable
    where = (f"image '{IMAGE_ID}', plane channel={plane_text(CHANNEL)} z={plane_text(Z_RAW)} "
             f"t={plane_text(T_RAW)} projection={plane_text(PROJECTION)}")
    sys.stderr.write(f"ERROR: {where}: {msg}\\n")
    sys.exit(1)


def describe_range(byte_range):
    if byte_range is None:
        return None
    if isinstance(byte_range, RangeByteRequest):
        return {"start": byte_range.start, "end": byte_range.end}
    if isinstance(byte_range, SuffixByteRequest):
        return {"suffix": byte_range.suffix}
    if isinstance(byte_range, OffsetByteRequest):
        return {"offset": byte_range.offset}
    return str(byte_range)


class CountingStore(WrapperStore):
    """Read-only wrapper over a zarr 3 store that records every get and refuses listing.

    All reads, including the coalescing and batch helpers zarr uses for sharded arrays, end in
    get(), which records {key, bytes[, range]} in request order. Synchronous I/O is switched off
    so zarr takes the async path through get(). Missing keys are recorded in `missing`.
    """

    def __init__(self, store):
        super().__init__(store)
        self.fetched = []  # [{"key": ..., "bytes": ..., "range": ...}]
        self.missing = []  # keys that were requested but do not exist

    @property
    def _supports_sync_io(self):
        return False

    @property
    def read_only(self):
        return True

    async def get(self, key, prototype=None, byte_range=None):
        entry = {"key": key, "bytes": 0}
        if byte_range is not None:
            entry["range"] = describe_range(byte_range)
        self.fetched.append(entry)  # recorded at request time, so the order is the request order
        buf = await self._store.get(key, prototype or default_buffer_prototype(), byte_range)
        if buf is None:
            self.fetched.remove(entry)
            self.missing.append(key)
            return None
        entry["bytes"] = len(buf)
        return buf

    async def get_partial_values(self, prototype, key_ranges):
        return [await self.get(key, prototype, byte_range) for key, byte_range in key_ranges]

    async def get_ranges(self, key, byte_ranges, *, prototype, max_concurrency=None, max_gap_bytes=None,
                         max_coalesced_bytes=None):
        # Store's own implementation runs over self.get. No gap filling: only requested bytes are read.
        kwargs = {"max_gap_bytes": 0}
        if max_concurrency is not None:
            kwargs["max_concurrency"] = max_concurrency
        if max_coalesced_bytes is not None:
            kwargs["max_coalesced_bytes"] = max_coalesced_bytes
        async for group in Store.get_ranges(self, key, byte_ranges, prototype=prototype, **kwargs):
            yield group

    async def _get_many(self, requests):
        for key, prototype, byte_range in requests:
            yield key, await self.get(key, prototype, byte_range)

    async def exists(self, key):
        # one GET instead of a HEAD, so it is counted too
        return (await self.get(key)) is not None

    @property
    def supports_listing(self):
        return False

    def _no_listing(self, *args, **kwargs):
        raise NotImplementedError("listing is not supported; keys are addressed directly")

    list = list_prefix = list_dir = _no_listing

    async def is_empty(self, prefix):
        self._no_listing()

    async def set(self, key, value):
        raise PermissionError("read-only store")

    async def set_if_not_exists(self, key, value):
        raise PermissionError("read-only store")

    async def delete(self, key):
        raise PermissionError("read-only store")

    def read_json(self, key):
        buf = sync(self.get(key))
        return None if buf is None else json.loads(buf.to_bytes())


def open_store(url, anon):
    """Read-only zarr 3 store for a local path, http(s)://, s3(a):// or gs:// location."""
    protocol, path = fsspec.core.split_protocol(url)
    if protocol in (None, "file"):
        if not os.path.exists(path):
            # zarr_url is a val, never staged: a local path is only visible if the executor mounts it
            fail(
                f"local OME-Zarr path '{path}' does not exist inside the task. "
                "On a container engine (docker, podman, singularity, apptainer), check that --zarr_mount is true "
                "and that the path is absolute and visible on the compute node. "
                "On Kubernetes (k8s), put the OME-Zarr under k8s.storageMountPath on a PVC (k8s.storageClaimName). "
                "On cloud executors (e.g. AWS Batch), use an s3:// or https:// URL."
            )
        return LocalStore(path, read_only=True)
    if protocol in ("http", "https"):
        storage_options = {}
    elif protocol in ("s3", "s3a"):
        # private buckets: default AWS credential chain; --anon for public buckets
        storage_options = {"anon": True} if anon else {}
    elif protocol == "gs":
        # private buckets: default Google credential chain (GOOGLE_APPLICATION_CREDENTIALS or metadata server)
        storage_options = {"token": "anon"} if anon else {}
    else:
        fail(f"unsupported location scheme '{protocol}://' in '{url}'; supported: {SUPPORTED_SCHEMES}")
    return FsspecStore.from_url(url, storage_options=storage_options, read_only=True)


def read_image_metadata(store):
    """Return (zarr_format, ngff_version, metadata_key, ome) for the image group at the store root.

    Detection without listing: zarr.json (Zarr v3, NGFF attributes under attributes.ome), then
    .zattrs (Zarr v2, NGFF attributes at the top level, version in multiscales[0].version).
    """
    supported = ", ".join(f"{v} (Zarr v{f})" for v, f in SUPPORTED_NGFF.items())
    group = store.read_json("zarr.json")
    if group is not None:
        zarr_format, key = 3, "zarr.json"
        if group.get("node_type") != "group":
            fail(f"{ZARR_URL}/zarr.json is a Zarr '{group.get('node_type')}', not a group: "
                 "give the location of the OME-Zarr image group")
        ome = (group.get("attributes") or {}).get("ome")
        version = (ome or {}).get("version")
    else:
        attrs = store.read_json(".zattrs")
        if attrs is None:
            fail(f"no zarr.json or .zattrs at {ZARR_URL}: not an OME-Zarr image group")
        zarr_format, key, ome = 2, ".zattrs", attrs
        multiscales = attrs.get("multiscales") or [{}]
        version = multiscales[0].get("version") if isinstance(multiscales[0], dict) else None
    if version is None:
        fail(f"{ZARR_URL}/{key} has no OME-Zarr (NGFF) version: not an OME-Zarr image group "
             f"(supported NGFF versions: {supported})")
    version = str(version)
    if version not in SUPPORTED_NGFF:
        fail(f"unsupported OME-Zarr (NGFF) version '{version}' in {ZARR_URL}/{key}; supported NGFF versions: {supported}")
    if SUPPORTED_NGFF[version] != zarr_format:
        fail(f"NGFF version '{version}' found in a Zarr v{zarr_format} group ({ZARR_URL}/{key}); "
             f"supported NGFF versions: {supported}")
    if not ome.get("multiscales"):
        fail(f"{ZARR_URL}/{key} has no 'multiscales'")
    return zarr_format, version, key, ome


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
    store = CountingStore(open_store(ZARR_URL, "--anon" in ARGS))

    zarr_format, ngff_version, meta_key, ome = read_image_metadata(store)
    ms = ome["multiscales"][0]
    axes = [a["name"] if isinstance(a, dict) else a for a in ms.get("axes", [])]
    if axes[-3:] != ["z", "y", "x"] or "c" not in axes:
        fail(f"expected axes [..., c, ..., z, y, x], got {axes}")
    level0 = ms["datasets"][0]
    labels = [ch.get("label", "") for ch in (ome.get("omero") or {}).get("channels", [])]
    if not labels:
        fail(f"{ZARR_URL}/{meta_key} has no omero.channels labels")
    c = pick_channel(labels, CHANNEL)

    arr = zarr.open_array(store=store, path=level0["path"], mode="r", zarr_format=zarr_format)
    shape = dict(zip(axes, arr.shape))
    nz = shape["z"]
    if "t" in axes:
        try:
            t = int(T_RAW)
        except (TypeError, ValueError):
            fail(f"t must be an integer, got '{T_RAW}'")
        nt = shape["t"]
        if not 0 <= t < nt:
            fail(f"t={t} out of range; valid t (0-based): 0-{nt - 1}")
    else:
        t = None
        if plane_text(T_RAW) != "0":
            fail("image has no t axis; --t must be 0")
    # c and t select the channel and time point; any other leading axis stays at index 0
    lead = tuple(c if ax == "c" else t if ax == "t" else 0 for ax in axes[:-3])

    if PROJECTION == "none":
        try:
            z = int(Z_RAW)
        except (TypeError, ValueError):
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
    for transform in level0.get("coordinateTransformations", []):
        if transform.get("type") == "scale":
            scale = dict(zip(axes, transform["scale"]))
    units = {a["name"]: a.get("unit", a.get("units")) for a in ms.get("axes", []) if isinstance(a, dict)}
    pixel_sizes = {ax: {"size": (scale or {}).get(ax), "unit": units.get(ax)} for ax in ("z", "y", "x")}

    def is_metadata(key):
        name = key.split("/")[-1]
        return name.startswith(".") or name == "zarr.json"

    chunk_keys = list(dict.fromkeys(f["key"] for f in store.fetched if not is_metadata(f["key"])))
    io = {
        "source_url": ZARR_URL,
        "zarr_format": zarr_format,
        "ngff_version": ngff_version,
        "level_path": level0["path"],
        # requested image and plane, as passed in the input tuple (z is null for a max projection)
        "image_id": IMAGE_ID,
        "plane_requested": {"channel": CHANNEL, "z": Z_RAW, "t": T_RAW, "projection": PROJECTION},
        # resolved plane
        "channel_requested": CHANNEL,
        "channel_label": labels[c],
        "channel_index": c,
        "projection": PROJECTION,
        "t": t,
        "z": z,
        "z_base": 0,
        "source_shape": dict(zip(axes, arr.shape)),
        # sharded arrays: chunks are the inner chunks, shards the stored objects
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
    if arr.shards is not None:
        io["source_shards"] = dict(zip(axes, arr.shards))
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
