#!/usr/bin/env python3
"""Cut the smfishquant verification fixtures from public idr0047 data.

Runs inside a Seqera Platform task (see main.nf). It writes:

- fixture.ome.zarr     NGFF 0.4 crop (2 channels x 25 z x 256 x 256) of IDR 4496763 level 0
- 4496770_TMR_z10.tif  full 2048 x 2048 uint16 TMR plane z=10 (0-based) of IDR 4496770, from the raw TIFF
- fixture_check.json   pixel-equality checks, plane mapping evidence and bytes read

Sources:
- OME-Zarr  https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr (anonymous, path-style S3)
- raw TIFF  EBI FTP idr0047-neuert-yeastmRNA/20181016-ftp/<dataset>/#1_Raw_Images/<name>.tif
"""

import argparse
import hashlib
import io
import json
import os
import time
import urllib.request

import numcodecs
import numpy as np
import requests
import skimage.exposure
import skimage.feature
import skimage.util
import tifffile
import zarr

ZARR_URL = "https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr"
FTP_PATH = "pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp"
RAW = {
    # IDR image ID -> (dataset, raw TIFF name), from experimentA/idr0047-experimentA-annotation.csv
    "4496763": ("Exp1_rep1", "Exp1_rep1_0min_im1.tif"),
    "4496770": ("Exp1_rep1", "Exp1_rep1_10min_im1.tif"),
}
CROP = 256
Z_SEL = 10  # 0-based, as idr_download_by_ids 0.45 (--z-stack, "first slice is 0")
TMR_LABEL = "5-TMR"
OTHER_LABEL = "3-CY5"

BYTES = {}


def md5(b):
    return hashlib.md5(b).hexdigest()


def get(url, key):
    t = time.time()
    r = requests.get(url, timeout=600)
    r.raise_for_status()
    BYTES[key] = BYTES.get(key, 0) + len(r.content)
    print(f"GET {url} {len(r.content)} B {time.time() - t:.1f}s", flush=True)
    return r.content


def get_raw_tiff(dataset, name, key):
    """Download a raw TIFF from EBI, trying https, http and ftp."""
    rel = f"{FTP_PATH}/{dataset}/%231_Raw_Images/{name}"
    errors = []
    for base in ("https://ftp.ebi.ac.uk", "http://ftp.ebi.ac.uk"):
        try:
            return get(f"{base}/{rel}", key), f"{base}/{rel}"
        except Exception as e:  # noqa: BLE001
            errors.append(f"{base}: {e}")
    url = f"ftp://ftp.ebi.ac.uk/{rel.replace('%23', '#')}"
    try:
        with urllib.request.urlopen(url, timeout=600) as fh:
            data = fh.read()
        BYTES[key] = BYTES.get(key, 0) + len(data)
        return data, url
    except Exception as e:  # noqa: BLE001
        errors.append(f"ftp: {e}")
    raise RuntimeError("; ".join(errors))


def zarr_chunk(level_meta, c, z, key):
    """Read and decode one level-0 chunk (one full (c, z) plane)."""
    raw = get(f"{ZARR_URL}/0/{c}/{z}/0/0", key)
    codec = numcodecs.get_codec(level_meta["compressor"])
    arr = np.frombuffer(codec.decode(raw), dtype=np.dtype(level_meta["dtype"]))
    return arr.reshape(level_meta["chunks"][2:])


def approx_spot_count(plane):
    """Approximate Galaxy CLAHE + spot_detection_2d (tutorial values) to choose the crop.

    The exact Galaxy count on the chosen crop comes from tests/data/make_expected.sh.
    """
    img = skimage.util.img_as_uint(skimage.exposure.equalize_adapthist(plane))
    blobs = skimage.feature.blob_log(img, threshold=0.25, threshold_rel=0, min_sigma=1, max_sigma=2)
    b = 10
    h, w = img.shape
    return int(sum(1 for y, x, _ in blobs if b <= y < h - b and b <= x < w - b))


def tiff_summary(data):
    with tifffile.TiffFile(io.BytesIO(data)) as tf:
        p0 = tf.pages[0]
        tags = {}
        for t in p0.tags.values():
            v = t.value
            if isinstance(v, (bytes, bytearray)):
                v = f"<{len(v)} bytes>"
            s = str(v)
            tags[t.name] = s if len(s) < 4000 else s[:4000] + "...(truncated)"
        return {
            "n_pages": len(tf.pages),
            "page0_shape": list(p0.shape),
            "page0_dtype": str(p0.dtype),
            "is_imagej": tf.is_imagej,
            "is_ome": tf.is_ome,
            "is_micromanager": tf.is_micromanager,
            "is_metaseries": getattr(tf, "is_metaseries", None),
            "imagej_metadata": {k: str(v)[:2000] for k, v in (tf.imagej_metadata or {}).items()},
            "series": [{"shape": list(s.shape), "axes": s.axes} for s in tf.series],
            "page0_tags": tags,
        }


def tiff_pages(data):
    with tifffile.TiffFile(io.BytesIO(data)) as tf:
        return [p.asarray() for p in tf.pages]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--outdir", default=".")
    args = ap.parse_args()
    out = args.outdir
    report = {"started": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}

    # --- OME-Zarr metadata -------------------------------------------------
    zattrs = json.loads(get(f"{ZARR_URL}/.zattrs", "zarr_metadata"))
    zarray = json.loads(get(f"{ZARR_URL}/0/.zarray", "zarr_metadata"))
    labels = [ch["label"] for ch in zattrs["omero"]["channels"]]
    c_tmr, c_oth = labels.index(TMR_LABEL), labels.index(OTHER_LABEL)
    nz = zarray["shape"][1]
    report["source_zarr"] = {
        "url": ZARR_URL, "zarray_level0": zarray, "channel_labels": labels,
        "multiscales_version": zattrs["multiscales"][0].get("version"),
        "axes": zattrs["multiscales"][0]["axes"],
        "level0_scale": zattrs["multiscales"][0]["datasets"][0]["coordinateTransformations"],
    }

    # --- Read the 2 x 25 level-0 planes needed (one chunk each) ------------
    planes = {}
    for c in (c_oth, c_tmr):
        for z in range(nz):
            planes[(c, z)] = zarr_chunk(zarray, c, z, "zarr_chunks")

    # --- Choose the crop: spots at TMR z=10 and on the TMR max projection --
    tmr10 = planes[(c_tmr, Z_SEL)]
    tmrmax = np.max(np.stack([planes[(c_tmr, z)] for z in range(nz)]), axis=0)
    H, W = tmr10.shape
    counts = {}
    for y0 in range(0, H - CROP + 1, 128):
        for x0 in range(0, W - CROP + 1, 128):
            sl = (slice(y0, y0 + CROP), slice(x0, x0 + CROP))
            counts[f"{y0},{x0}"] = {"z10": approx_spot_count(tmr10[sl]), "max": approx_spot_count(tmrmax[sl])}
    # maximise the smaller of the two counts; ties -> larger z10 count, then smallest offset
    best = max(counts.items(), key=lambda kv: (min(kv[1].values()), kv[1]["z10"],
                                               -int(kv[0].split(",")[0]), -int(kv[0].split(",")[1])))
    y0, x0 = (int(v) for v in best[0].split(","))
    report["crop"] = {
        "y0": y0, "x0": x0, "size": CROP, "chooser": "maximise min(approximate tutorial-parameter spot count at TMR z=10, "
        "same on the TMR max projection over z) over a 128-px grid of 256x256 crops; approximation = skimage CLAHE + "
        "blob_log(threshold 0.25, sigma 1-2), boundary 10, in this task's scikit-image",
        "approx_counts": counts, "approx_count_chosen": best[1],
    }

    # --- Write fixture.ome.zarr (NGFF 0.4) ---------------------------------
    zpath = os.path.join(out, "fixture.ome.zarr")
    store = zarr.DirectoryStore(zpath, dimension_separator="/")
    root = zarr.group(store=store, overwrite=True)
    chans = [c_oth, c_tmr]
    crop = np.stack([np.stack([planes[(c, z)][y0:y0 + CROP, x0:x0 + CROP] for z in range(nz)]) for c in chans])
    root.create_dataset(
        "0", data=crop, chunks=(1, 1, CROP, CROP), dtype="<u2",
        compressor=numcodecs.Blosc(cname="lz4", clevel=5, shuffle=numcodecs.Blosc.SHUFFLE),
        dimension_separator="/", fill_value=0,
    )
    ms = zattrs["multiscales"][0]
    root.attrs["multiscales"] = [{
        "version": "0.4", "name": "4496763_crop",
        "axes": ms["axes"],
        "datasets": [{"path": "0", "coordinateTransformations": ms["datasets"][0]["coordinateTransformations"]}],
    }]
    om = dict(zattrs["omero"])
    om["channels"] = [zattrs["omero"]["channels"][c] for c in chans]
    om["name"] = "4496763_crop"
    root.attrs["omero"] = om
    root.attrs["smfishquant_fixture"] = {
        "source": ZARR_URL, "source_level": "0", "source_channel_indices": chans,
        "crop_yx_offset": [y0, x0], "crop_size": [CROP, CROP],
    }

    # --- Raw TIFFs: plane mapping and the 4496770 plane --------------------
    raw63, url63 = get_raw_tiff(*RAW["4496763"], "raw_tiff_4496763")
    pages63 = tiff_pages(raw63)
    md5_to_page = {}
    for i, p in enumerate(pages63):
        md5_to_page.setdefault(md5(np.ascontiguousarray(p).tobytes()), i)
    mapping = {}
    for (c, z), a in planes.items():
        mapping[f"c{c}_z{z}"] = md5_to_page.get(md5(np.ascontiguousarray(a).tobytes()))
    tmr_page = mapping[f"c{c_tmr}_z{Z_SEL}"]
    report["raw_4496763"] = {
        "url": url63, "bytes": len(raw63), "md5": md5(raw63), "tiff": tiff_summary(raw63),
        "zarr_plane_to_tiff_page": mapping,
        "tmr_z10_page": tmr_page,
    }
    del raw63, pages63
    if tmr_page is None:
        with open(os.path.join(out, "fixture_check.json"), "w") as fh:
            json.dump(report, fh, indent=1, sort_keys=True)
        raise RuntimeError("zarr TMR z=10 plane not found among the raw TIFF pages")

    raw70, url70 = get_raw_tiff(*RAW["4496770"], "raw_tiff_4496770")
    summ70 = tiff_summary(raw70)
    with tifffile.TiffFile(io.BytesIO(raw70)) as tf:
        plane70 = tf.pages[tmr_page].asarray()
    assert plane70.dtype == np.uint16 and plane70.shape == (2048, 2048), (plane70.dtype, plane70.shape)
    p70 = os.path.join(out, "4496770_TMR_z10.tif")
    tifffile.imwrite(p70, plane70, compression="zlib", metadata=None)
    report["raw_4496770"] = {
        "url": url70, "bytes": len(raw70), "md5": md5(raw70), "tiff": summ70,
        "page_used": tmr_page, "page_rule": "same page index as zarr (5-TMR, z=10) in 4496763's raw TIFF",
        "plane_md5_c_order": md5(np.ascontiguousarray(plane70).tobytes()),
    }
    del raw70

    # --- Checks -----------------------------------------------------------
    fx = zarr.open_group(zpath, mode="r")
    fresh = zarr_chunk(zarray, c_tmr, Z_SEL, "zarr_check_reread")
    reread = tifffile.imread(p70)
    checks = {
        "fixture_tmr_z10_equals_public_crop": bool(np.array_equal(fx["0"][1, Z_SEL], fresh[y0:y0 + CROP, x0:x0 + CROP])),
        "fixture_all_planes_equal_public_crop": bool(all(
            np.array_equal(fx["0"][i, z], planes[(c, z)][y0:y0 + CROP, x0:x0 + CROP])
            for i, c in enumerate(chans) for z in range(nz))),
        "zarr_planes_all_found_in_raw_tiff": all(v is not None for v in mapping.values()),
        "4496770_tif_roundtrip_equal": bool(np.array_equal(reread, plane70)),
        "fixture_shape": list(fx["0"].shape), "fixture_chunks": list(fx["0"].chunks),
        "fixture_channel_labels": [c["label"] for c in fx.attrs["omero"]["channels"]],
    }
    report["checks"] = checks
    report["bytes_read"] = BYTES
    report["bytes_read_total"] = sum(BYTES.values())
    report["finished"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    with open(os.path.join(out, "fixture_check.json"), "w") as fh:
        json.dump(report, fh, indent=1, sort_keys=True)
    assert checks["fixture_tmr_z10_equals_public_crop"] and checks["fixture_all_planes_equal_public_crop"]
    assert checks["zarr_planes_all_found_in_raw_tiff"] and checks["4496770_tif_roundtrip_equal"]
    print(json.dumps(checks, indent=1))


if __name__ == "__main__":
    main()
