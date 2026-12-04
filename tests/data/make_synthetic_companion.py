#!/usr/bin/env python3
"""Write a small synthetic OME companion image for the raw-row (conversion) tests.

Output (in OUTDIR, default tests/data/synthetic_companion):
  synth.companion.ome   OME-XML companion: 1 image, 2 channels (TMR, DAPI), 3 z,
                        64 x 48 px, PhysicalSizeX 0.11 um, PhysicalSizeY 0.13 um,
                        PhysicalSizeZ 0.2 um
  synth_C0.ome.tif      3 pages (z 0-2) of channel 0, BinaryOnly OME-TIFF
  synth_C1.ome.tif      3 pages (z 0-2) of channel 1, BinaryOnly OME-TIFF
  samplesheet_synthetic.csv  a one-row samplesheet: this image as a raw row, path relative to the samplesheet

Pixel value at (c, z, y, x) = 1000*c + 100*z + (x + 2*y) % 97, uint16.
Standard library only; output is byte-reproducible (fixed UUIDs).

Usage: python3 tests/data/make_synthetic_companion.py [OUTDIR]
"""

import struct
import sys
from pathlib import Path

SIZE_X, SIZE_Y, SIZE_Z = 64, 48, 3
CHANNELS = ["TMR", "DAPI"]
PHYS = {"X": "0.11", "Y": "0.13", "Z": "0.2"}
COMPANION = "synth.companion.ome"
NS = "http://www.openmicroscopy.org/Schemas/OME/2016-06"
UUID_COMPANION = "urn:uuid:00000000-0000-4000-8000-000000000000"


def tiff_uuid(c):
    return f"urn:uuid:00000000-0000-4000-8000-00000000000{c + 1}"


def tiff_name(c):
    return f"synth_C{c}.ome.tif"


def plane(c, z):
    return b"".join(
        struct.pack("<H", 1000 * c + 100 * z + (x + 2 * y) % 97)
        for y in range(SIZE_Y)
        for x in range(SIZE_X)
    )


def write_tiff(path, pages, description):
    """Uncompressed little-endian multi-page uint16 TIFF; description on page 0."""
    desc = description.encode("utf-8") + b"\0"
    out = bytearray(b"II*\0" + struct.pack("<I", 0))
    first_ifd_ptr = 4
    desc_offset = len(out)
    out += desc
    prev_ptr = first_ifd_ptr
    for i, data in enumerate(pages):
        if len(out) % 2:
            out += b"\0"
        data_offset = len(out)
        out += data
        if len(out) % 2:
            out += b"\0"
        tags = [
            (256, 3, 1, SIZE_X),
            (257, 3, 1, SIZE_Y),
            (258, 3, 1, 16),
            (259, 3, 1, 1),
            (262, 3, 1, 1),
        ]
        if i == 0:
            tags.append((270, 2, len(desc), desc_offset))
        tags += [
            (273, 4, 1, data_offset),
            (277, 3, 1, 1),
            (278, 3, 1, SIZE_Y),
            (279, 4, 1, len(data)),
            (284, 3, 1, 1),
            (339, 3, 1, 1),
        ]
        ifd_offset = len(out)
        struct.pack_into("<I", out, prev_ptr, ifd_offset)
        out += struct.pack("<H", len(tags))
        for tag, typ, count, value in tags:
            packed = struct.pack("<H", value) + b"\0\0" if typ == 3 else struct.pack("<I", value)
            out += struct.pack("<HHI", tag, typ, count) + packed
        prev_ptr = len(out)
        out += struct.pack("<I", 0)
    Path(path).write_bytes(bytes(out))


def companion_xml():
    channels = "".join(
        f'<Channel ID="Channel:0:{c}" Name="{name}" SamplesPerPixel="1"/>'
        for c, name in enumerate(CHANNELS)
    )
    tiffdata = "".join(
        f'<TiffData FirstC="{c}" FirstT="0" FirstZ="0" IFD="0" PlaneCount="{SIZE_Z}">'
        f'<UUID FileName="{tiff_name(c)}">{tiff_uuid(c)}</UUID></TiffData>'
        for c in range(len(CHANNELS))
    )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<OME xmlns="{NS}" UUID="{UUID_COMPANION}" Creator="smfishquant make_synthetic_companion.py">'
        '<Image ID="Image:0" Name="Synth_rep1_10min_im1">'
        f'<Pixels ID="Pixels:0" DimensionOrder="XYZCT" Type="uint16" BigEndian="false" '
        f'SizeX="{SIZE_X}" SizeY="{SIZE_Y}" SizeZ="{SIZE_Z}" SizeC="{len(CHANNELS)}" SizeT="1" '
        f'PhysicalSizeX="{PHYS["X"]}" PhysicalSizeXUnit="µm" '
        f'PhysicalSizeY="{PHYS["Y"]}" PhysicalSizeYUnit="µm" '
        f'PhysicalSizeZ="{PHYS["Z"]}" PhysicalSizeZUnit="µm">'
        f"{channels}{tiffdata}"
        "</Pixels></Image></OME>\n"
    )


def main():
    outdir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent / "synthetic_companion")
    outdir.mkdir(parents=True, exist_ok=True)
    (outdir / COMPANION).write_text(companion_xml(), encoding="utf-8")
    for c in range(len(CHANNELS)):
        desc = (
            '<?xml version="1.0" encoding="UTF-8"?>'
            f'<OME xmlns="{NS}" UUID="{tiff_uuid(c)}">'
            f'<BinaryOnly MetadataFile="{COMPANION}" UUID="{UUID_COMPANION}"/></OME>'
        )
        write_tiff(outdir / tiff_name(c), [plane(c, z) for z in range(SIZE_Z)], desc)
    (outdir / "samplesheet_synthetic.csv").write_text(
        "image_id,zarr,raw,dataset,timepoint,replicate\n"
        f"9000001,,{COMPANION},Synth_rep1,10min,1\n"
    )


if __name__ == "__main__":
    main()
