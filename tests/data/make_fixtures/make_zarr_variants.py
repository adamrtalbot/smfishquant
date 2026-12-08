#!/usr/bin/env python3
"""Build the Zarr v3 / OME-Zarr 0.5 and multi-time-point v2 fixtures from fixture.ome.zarr.

Pinned environment (conda-forge, linux-64): make_fixtures/zarr_variants.lock.txt
  (python 3.12, zarr-python 3.1.6, numcodecs 0.17.1, numpy 2.5.5)
  micromamba create -y -p ENV --file tests/data/make_fixtures/zarr_variants.lock.txt
  ENV/bin/python tests/data/make_fixtures/make_zarr_variants.py [--out DIR]

Writes into --out (default: tests/data, the parent of this script's directory):
- fixture_v3.ome.zarr  Zarr v3 / OME-Zarr 0.5 copy of fixture.ome.zarr: same axes c,z,y,x, shape
  (2,25,256,256), uint16, omero channels and scale. Level 0 is sharded: inner chunk (1,1,256,256)
  = one y,x plane, shard (1,5,256,256) = 5 z-planes.
- fixture_t.ome.zarr   NGFF 0.4 / Zarr v2, axes t,c,z,y,x, shape (3,2,5,64,64), one chunk per
  (t,c,z) plane, blosc lz4, dimension_separator '/'. Mapping: frame t, channel c, z j, y, x =
  fixture[c, t + j, Y0 + y, X0 + x] with (Y0, X0) = (96, 160), t in 0..2, j in 0..4.
- zarr_variants.md5    md5 of every file under both fixtures, sorted by path, relative to --out.
"""

import argparse
import hashlib
import json
import shutil
from pathlib import Path

import numpy as np
import zarr
from numcodecs import Blosc
from zarr.codecs import BloscCodec

NT, NZ, SHARD_Z = 3, 5, 5
Y0, X0, SIZE = 96, 160, 64
FIXTURES = ("fixture_v3.ome.zarr", "fixture_t.ome.zarr")


def build(src: Path, out: Path):
    g = zarr.open_group(src, mode="r")
    attrs = g.attrs.asdict()
    ms = attrs["multiscales"][0]
    assert [d["path"] for d in ms["datasets"]] == ["0"], "fixture has extra levels; copy them"
    data = g["0"][...]
    assert data.shape == (2, 25, 256, 256) and data.dtype == np.uint16

    # --- v3 / OME-Zarr 0.5, sharded level 0
    v3 = out / FIXTURES[0]
    ms5 = {k: v for k, v in ms.items() if k != "version"}
    omero = {k: v for k, v in attrs["omero"].items() if k != "version"}
    grp = zarr.create_group(v3, zarr_format=3, attributes={"ome": {"version": "0.5", "multiscales": [ms5], "omero": omero}})
    arr = grp.create_array(
        "0", shape=data.shape, dtype=data.dtype, chunks=(1, 1, 256, 256), shards=(1, SHARD_Z, 256, 256),
        compressors=BloscCodec(cname="lz4", clevel=5, shuffle="shuffle"), fill_value=0,
        dimension_names=["c", "z", "y", "x"],
    )
    arr[...] = data

    # --- multi-time-point v2
    tdir = out / FIXTURES[1]
    crop = data[:, :, Y0 : Y0 + SIZE, X0 : X0 + SIZE]
    tdata = np.stack([crop[:, t : t + NZ] for t in range(NT)])  # t,c,z,y,x
    scale = ms["datasets"][0]["coordinateTransformations"][0]["scale"]
    axes = [{"name": "t", "type": "time"}] + ms["axes"]
    tattrs = {
        "multiscales": [{
            "axes": axes, "name": "fixture_t", "version": "0.4",
            "datasets": [{"path": "0", "coordinateTransformations": [{"type": "scale", "scale": [1.0] + scale}]}],
        }],
        "omero": {**attrs["omero"], "name": "fixture_t"},
        "smfishquant_fixture": {
            "source": "tests/data/fixture.ome.zarr", "crop_yx_offset": [Y0, X0], "crop_size": [SIZE, SIZE],
            "frame_z_mapping": "frame t, z j = fixture z t+j",
        },
    }
    tg = zarr.create_group(tdir, zarr_format=2, attributes=tattrs)
    ta = tg.create_array(
        "0", shape=tdata.shape, dtype=tdata.dtype, chunks=(1, 1, 1, SIZE, SIZE),
        compressors=Blosc(cname="lz4", clevel=5, shuffle=1), fill_value=0,
        chunk_key_encoding={"name": "v2", "separator": "/"},
    )
    ta[...] = tdata
    return data, tdata


def verify(src: Path, out: Path, data, tdata):
    # (a) v3 level 0 equals the v2 fixture
    v3 = zarr.open_group(out / FIXTURES[0], mode="r")
    a = v3["0"]
    assert np.array_equal(a[...], zarr.open_group(src, mode="r")["0"][...])
    meta = json.loads((out / FIXTURES[0] / "zarr.json").read_text())
    assert meta["attributes"]["ome"]["version"] == "0.5"
    l0 = json.loads((out / FIXTURES[0] / "0" / "zarr.json").read_text())
    assert l0["codecs"][0]["name"] == "sharding_indexed", l0["codecs"]
    # (b) t fixture frame t, z j = fixture crop z t+j, both channels
    t = zarr.open_group(out / FIXTURES[1], mode="r")["0"][...]
    assert t.shape == (NT, 2, NZ, SIZE, SIZE)
    for ti in range(NT):
        for j in range(NZ):
            assert np.array_equal(t[ti, :, j], data[:, ti + j, Y0 : Y0 + SIZE, X0 : X0 + SIZE])
    for c in range(2):
        for i in range(NT):
            for k in range(i + 1, NT):
                assert not np.array_equal(t[i, c], t[k, c]), f"frames {i},{k} equal in channel {c}"
    assert (out / FIXTURES[1] / "0" / "0" / "0" / "0" / "0" / "0").is_file()  # '/' separator


def manifest(out: Path):
    files = sorted(p for f in FIXTURES for p in (out / f).rglob("*") if p.is_file())
    lines = [f"{hashlib.md5(p.read_bytes()).hexdigest()}  {p.relative_to(out).as_posix()}" for p in files]
    (out / "zarr_variants.md5").write_text("\n".join(sorted(lines, key=lambda s: s.split("  ", 1)[1])) + "\n")


if __name__ == "__main__":
    here = Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=here)
    ap.add_argument("--src", type=Path, default=here / "fixture.ome.zarr")
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    for f in FIXTURES:
        shutil.rmtree(a.out / f, ignore_errors=True)
    data, tdata = build(a.src, a.out)
    verify(a.src, a.out, data, tdata)
    manifest(a.out)
