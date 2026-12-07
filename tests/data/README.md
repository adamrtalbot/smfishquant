# Test data

| Path | What | Made by |
|---|---|---|
| `fixture.ome.zarr` | NGFF 0.4 crop of IDR 4496763 (`3-CY5`, `5-TMR`; 25 z; 256×256) | `make_fixtures/main.nf` |
| `fixture_v3.ome.zarr` | Zarr v3 / OME-Zarr 0.5 copy of `fixture.ome.zarr` (same axes c,z,y,x, shape, values, channels, scale; `ome` key in `zarr.json`); level 0 sharded (`sharding_indexed`, inner chunk 1×1×256×256, shard 1×5×256×256) | `make_fixtures/make_zarr_variants.py` |
| `fixture_t.ome.zarr` | NGFF 0.4 / Zarr v2, axes t,c,z,y,x, shape 3×2×5×64×64, one chunk per (t,c,z) plane, `/` separator. Frame t, z j = `fixture.ome.zarr` z t+j, crop y 96, x 160 (size 64) | `make_fixtures/make_zarr_variants.py` |
| `zarr_variants.md5` | md5 of every file in both fixtures; `cd tests/data && md5sum -c zarr_variants.md5` | `make_fixtures/make_zarr_variants.py` (pinned env: `make_fixtures/zarr_variants.lock.txt`; rerun with `--out DIR` and compare manifests) |
| `4496770_TMR_z10.tif` | IDR 4496770, `5-TMR`, z=10 (0-based), 2048×2048 uint16 | `make_fixtures/main.nf` |
| `fixture_check.json` | that run's checks, plane mapping and bytes read | `make_fixtures/main.nf` |
| `expected/` | Galaxy-tool expected outputs | `bash tests/data/make_expected.sh` |
| `bbbc014/image85-H-01-00.tif` | BBBC014 nuclei image (Zenodo 14205500 file, unchanged, md5 `aa63196d371c8f20a703bd4eeef5be58`), 1360×1024 uint8, one plane | `bash tests/data/make_fixtures/make_bbbc014.sh` |
| `bbbc014/image85.ome.zarr` | bioformats2raw 0.12.1 output of that TIFF: NGFF 0.4, axes t,c,z,y,x, level 0 1×1×1×1024×1360, channel `Channel 0` (byte-reproducible) | `make_fixtures/make_bbbc014.sh` |
| `bbbc014/image85_imagej_roi_count.txt` | number of ImageJ ROIs (258) in the published `image85-H-01-00.tif.tabular` on Zenodo 14205500 | `make_fixtures/make_bbbc014.sh` |
| `expected_nuclei/` | Galaxy-tool expected outputs of the WorkflowHub 1259 steps before OMERO, for `image85`: raw plane (`_raw`, uint8), CLAHE (`_clahe`, uint16), Gaussian σ 3 (`_gaussian`, uint16), Otsu binary (`_otsu`, uint8 0/255), labels (`_labels`, uint16), features TSV (`_features.tsv`, Galaxy's own file). Images are lossless zlib TIFFs; `image85_summary.json` gives, per image, the md5 of the raw array bytes and of Galaxy's uncompressed file, plus the Otsu threshold, the object count and the ImageJ ROI count | `bash tests/data/make_expected_nuclei.sh` |
| `make_expected/galaxy/` | vendored Galaxy tool scripts (MIT) at pinned commits | |
| `make_expected/envs/` | conda env files from the tool XML pins (`*.yml`) and their locks (`*.lock.txt`) | |
| `synthetic_companion/` | raw-row (conversion) test input: `synth.companion.ome` with 2 BinaryOnly OME-TIFFs (channels `TMR`, `DAPI`; 3 z; 64×48; PhysicalSize X/Y/Z 0.11/0.13/0.2 µm) and a one-row `samplesheet_synthetic.csv` (image ID 9000001, `raw` relative to the samplesheet) | `python3 tests/data/make_synthetic_companion.py` (stdlib only, byte-reproducible) |

Provenance: `fixture.ome.zarr` is cut (y 768, x 1792) from the public OME-Zarr of IDR image 4496763 (idr0047 `Exp1_rep1_0min_im1`); `4496770_TMR_z10.tif` is one plane of the raw idr0047 image 4496770 (`Exp1_rep1_10min_im1`, the GTN tutorial image). Galaxy tool versions and pinned commits: `make_expected/galaxy/README.md`. Size cap: `du -sb tests/data` ≤ 26,214,400 bytes.

BBBC014 provenance: `bbbc014/image85-H-01-00.tif` is <https://zenodo.org/records/14205500/files/image85-H-01-00.tif> (Zenodo 14205500, "Galaxy Training Data for 'Overview of the Galaxy OMERO-suite'", CC BY 4.0), the WorkflowHub 1259 test input. Its pixels are those of BBBC014 v1 `Channel 2-01-H-01-00.Bmp` (<https://bbbc.broadinstitute.org/BBBC014>, CC BY 3.0, Ilya Ravkin). Cite: Ljosa V, Sokolnicki KL, Carpenter AE (2012) Annotated high-throughput microscopy image sets for validation. Nat Methods 9:637, doi:10.1038/nmeth.2083. `make_expected_nuclei.sh` asserts that the plane read from `image85.ome.zarr` (`Channel 0`, z 0) equals the TIFF pixels, which is what Galaxy's bfconvert step 3 passes on. Our label count (233) differs from the published ROI count (258) because the published ROIs were made without the CLAHE step: Otsu on the Gaussian (σ 3) of the raw plane gives 258 objects with a mask pixel-identical to the ROIs, while WorkflowHub 1259 v1 applies the Gaussian to the CLAHE image.
