# idr0047 data facts

Checked on 2026-12-03. Metadata reads (`.zattrs`, `.zarray`, IDR JSON API, IDR GitHub companions and annotations) ran on the Factory host. Pixel data was read only inside the Seqera Platform runs listed below (see `docs/runs.md`), except for the 4496770 raw TIFF that run `smfishquant-fetchraw-2` copied to S3 for the investigation in `docs/verification.md`. The user's answer of 2026-12-03 allows host reads; nothing from that copy is committed.

## Public OME-Zarr `4496763.zarr`

URL: `https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr` (= `s3://idr/zarr/v0.4/idr0047A/4496763.zarr`, anonymous, path-style). IDR image 4496763 = `Exp1_rep1_0min_im1.tif`, dataset Exp1_rep1.

| Fact                                                      | Value                                                                                                                                                                                                |
| --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Format                                                    | Zarr v2 (`.zgroup` `zarr_format: 2`), NGFF `multiscales[0].version` **0.4**, written by `omero-zarr` 0.4.0                                                                                           |
| Axes                                                      | `c` (channel), `z` (space, `micrometer`), `y` (space, no unit), `x` (space, no unit)                                                                                                                 |
| Levels                                                    | 6 (`0`–`5`), 2× downsampling in y/x only                                                                                                                                                             |
| Level 0 shape                                             | `[4, 25, 2048, 2048]` (c, z, y, x)                                                                                                                                                                   |
| Level 0 chunks                                            | `[1, 1, 2048, 2048]`: one chunk per (c, z) plane; reading one plane reads one chunk (≈ 5.2–5.8 MB compressed)                                                                                        |
| Level 1–4 shapes                                          | `[4,25,1024,1024]`, `[4,25,512,512]`, `[4,25,256,256]`, `[4,25,128,128]`, chunks one plane each                                                                                                      |
| dtype                                                     | `<u2` (uint16)                                                                                                                                                                                       |
| Compressor                                                | Blosc lz4, clevel 5, byte shuffle; `dimension_separator` `/`; `fill_value` 0                                                                                                                         |
| Channel labels (`omero.channels[].label`), in index order | `3-CY5`, **`5-TMR`**, `1-DAPI`, `7-TRANS`                                                                                                                                                            |
| Physical sizes                                            | level 0 `scale` `[1.0, 0.20000000000000018, 1.0, 1.0]`: z step 0.2 µm. x/y have no unit and scale 1.0: **no physical pixel size**. The raw TIFF's Micro-Manager metadata also has `PixelSize_um: 0`. |
| `omero.rdefs`                                             | `defaultZ` 12, `defaultT` 0                                                                                                                                                                          |
| `0/.zattrs`, `OME/METADATA.ome.xml`                       | not present (HTTP 404)                                                                                                                                                                               |

The TMR channel label is **`5-TMR`**, not `TMR`. The labels come from the acquisition software (Micro-Manager `ChNames` `["3-CY5","5-TMR","1-DAPI","7-TRANS"]`; the prefix is the filter-block position). The study annotation calls the channels TRANS, DAPI, TMR and CY5.

### Endpoints

- `https://livingobjects.ebi.ac.uk/...` works anonymously from the Factory host and from AWS eu-west-2 (HTTP 200 for `.zattrs`, `.zarray` and chunks).
- `https://uk1s3.embassy.ebi.ac.uk/...` refuses connections: `curl: (7) Failed to connect to uk1s3.embassy.ebi.ac.uk:443 ... Could not connect to server` (2026-12-03, Factory host).

## Raw TIFFs on the EBI FTP

- `ftp.ebi.ac.uk:443` refused connections from the Factory host (2026-12-03). From AWS eu-west-2, HTTPS worked for one request and was refused for others (`Errno 111 Connection refused`, run `smfishquant-fetchraw-1`); `http://ftp.ebi.ac.uk/...` worked each time. Folder names start with `#`, written as `%23`.
- Raw image paths: `20181016-ftp/<dataset>/#1_Raw_Images/<image name>`. IDR image name → dataset is in `experimentA/idr0047-experimentA-annotation.csv`. The companion `.ome` files in `companions/` describe only the processed images in `#2_Analyzed_images` (5-channel "3D" and 7-channel "Projection" images); the raw images are imported directly with `loci.formats.in.OMETiffReader`/`TiffReader` (`experimentA/readers.txt`).
- Each raw image is a Micro-Manager 1.4.13 OME-TIFF + ImageJ hyperstack: 100 pages of 2048×2048 uint16, uncompressed, 839,285,510 bytes (4496770) and 839,292,344 bytes (4496763). OME-XML: `DimensionOrder="XYCZT"`, `SizeC="4" SizeZ="25" SizeT="1"`, channels `3-CY5`, `5-TMR`, `1-DAPI`, `7-TRANS`, `PhysicalSizeZ="0.20000000000000018"`, no `PhysicalSizeX/Y`. So **page = c + 4·z** (0-based).
- Proof of the page mapping: in run `smfishquant-fixtures-1`, every one of the 50 level-0 planes read from `4496763.zarr` (c = 0, 1; z = 0–24) is byte-identical to page `c + 4·z` of `Exp1_rep1_0min_im1.tif` (`fixture_check.json`, `raw_4496763.zarr_plane_to_tiff_page`). OMERO's (c, z) is therefore the raw file's (c, z).

## IDR OMERO

- `https://idr.openmicroscopy.org/webclient/imgData/4496770/` (and 4496763) returned `"Exception": "Error instantiating pixel buffer: /OMERO/ManagedRepository/.../Exp1_rep1_10min_im1.tif"` on 2026-12-03. So `idr_download_by_ids` could not fetch these planes that day; the fixtures use the raw TIFF instead.
- Image metadata via the API works: 4496770 = `Exp1_rep1_10min_im1.tif`, dataset Exp1_rep1 (4451), uint16; 4496763 = `Exp1_rep1_0min_im1.tif`.

## Fixture provenance

All committed fixtures were produced by Seqera Platform run **`smfishquant-fixtures-1`**, <https://cloud.seqera.io/orgs/scidev/workspaces/testing/watch/5ZTCuVmNZsTDxD>, from `tests/data/make_fixtures/main.nf` at commit `2e70e94134b2011d2c8ac5417cf165efa98b33ee` (`make_fixtures.py` is unchanged at HEAD), container `community.wave.seqera.io/library/python_numpy_zarr_numcodecs_pruned:9f807e124c32d066`. The run published to `s3://scidev-playground-eu-west-2/smfishquant/fixtures/smfishquant-fixtures-1/`, and only those files were downloaded.

| File                             | Source                                                                                                                                                                          | Plane / offset                                                                                                                                                                   | md5                                                                                                   |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `tests/data/fixture.ome.zarr`    | `https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr`, level `0`                                                                                                | channels 0 (`3-CY5`) and 1 (`5-TMR`) in that order, all z 0–24, crop y 768–1023, x 1792–2047 (`crop_yx_offset [768, 1792]`, also in the group's `smfishquant_fixture` attribute) | md5 of `find . -type f \| sort \| xargs md5sum` inside the folder: `7a87d195b0211ea06d3eec94cb2b7a6d` |
| `tests/data/4496770_TMR_z10.tif` | `https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif` (file md5 `a66ac77bc1d0a18df7a3bdc6016a0c45`) | page 41 = c 1 (`5-TMR`), z 10 (0-based); zlib-compressed TIFF, pixel values unchanged; md5 of the C-order array bytes `fixture_check.json`: `raw_4496770.plane_md5_c_order`      | `42d4d7d5bbd41f2fe56d222a56a5b9b2`                                                                    |
| `tests/data/fixture_check.json`  | the run's own report                                                                                                                                                            |                                                                                                                                                                                  | `d873e8d1c503420a2e7a856eb1bd0fd7`                                                                    |

`fixture.ome.zarr`: NGFF 0.4, one level (`0`), shape `[2, 25, 256, 256]`, chunks `[1, 1, 256, 256]` (one chunk per (c, z) plane), uint16, Blosc lz4 clevel 5 shuffle as in the source, axes and level-0 scale copied from the source, `omero.channels` = the source entries for `3-CY5` and `5-TMR`. `ome_zarr info tests/data/fixture.ome.zarr` (ome-zarr 0.9.0) lists Multiscales + OMERO metadata and data `(2, 25, 256, 256)`.

The crop was chosen as the 256×256 window (128-px grid) with the most spots at TMR z=10 with the tutorial values, using an approximation in the task (scikit-image 0.24 CLAHE + `blob_log`). The exact Galaxy count on the chosen crop is 19 (`tests/data/expected/spot_counts.tsv`).

`fixture_check.json` reports, all `true`: the fixture's TMR z=10 plane equals the matching crop of a fresh read of the public chunk `0/1/10/0/0`; all 50 fixture planes equal the public crops; every read zarr plane was found in the raw TIFF; the written 4496770 TIFF reads back equal to the fetched plane. Bytes read by the task: 258,656,515 (50 zarr chunks) + 5,769,919 (check re-read) + 5,869 (metadata) + 839,292,344 + 839,285,510 (two raw TIFFs) = 1,943,010,157.

### Max projection and the tutorial values

Run `smfishquant-fixtures-2` (<https://cloud.seqera.io/orgs/scidev/workspaces/testing/watch/4wRQTjwkqkWoiW>, commit `d3efb0b`) tried to choose a crop with spots both at z=10 and on the TMR maximum projection with the tutorial values. Over all 225 windows the largest min(z10, max) count was 1, and no window had more than 2 approximate max-projection spots (its report is not committed; the run-1 crop scored z10 19, max 0 in it). With threshold 0.25, the max projection has almost no detections anywhere on 4496763, so the run-1 crop was kept. On it, the Galaxy max-projection table with the tutorial values is empty, and Galaxy's `points2labelimage` fails on an empty table, so there is no tutorial-value label image or overlay for the max projection. The workflow values give 3,558 spots there.

## Image list and IDR image IDs (ingest manifest)

Checked on 2026-12-03 with `bin/make_idr0047_manifest.py`, which writes `assets/idr0047_manifest.tsv`.

- IDR project `idr0047-neuert-yeastmrna/experimentA` (ID 503) has 5 raw datasets and 337 raw images: Exp1_rep1 63 (dataset 4451), Exp1_rep2 64 (4453), Exp2_rep1 72 (4455), Exp2_rep2 71 (4457), Exp2_rep3 67 (4459). The `... processed` datasets (4511–4515) hold the analysed images and are not ingested.
- The EBI FTP `#1_Raw_Images` folders list the same counts (63, 64, 72, 71, 67 `.tif` files; directory listings over `http://ftp.ebi.ac.uk`, about 800 MB each).
- The study annotation file (`experimentA/idr0047-experimentA-annotation.csv` at commit `0171413e10b4add7ad1cd1f488b24313f87f3948`) has 339 raw rows. It differs from IDR and the FTP in 6 images: `Exp2_rep2_10min_im4.tif` and `Exp2_rep2_60min_im4.tif` are in IDR and on the FTP but have no annotation row; `Exp2_rep3_1min_im1`–`im4.tif` have annotation rows but are neither in IDR nor on the FTP. The manifest follows IDR (337 images); dataset, time point and replicate come from the image names, which match the annotation wherever both exist.
- 4496763 = `Exp1_rep1_0min_im1` and 4496770 = `Exp1_rep1_10min_im1` (dataset Exp1_rep1, replicate 1).

## bioformats2raw on idr0047 (ingest)

Checked on 2026-12-03 on the Factory host, with the nf-core module's container `community.wave.seqera.io/library/bioformats2raw:0.12.1--503439f3c2940fe1` (Bio-Formats 8.5.0):

- Raw `Exp1_rep1_0min_im1.tif` (839,292,344 bytes, md5 `6deb19a04a91cc04a16a022b735b52ca`, downloaded over `http://ftp.ebi.ac.uk`) converts in about 15 s with `--max-workers 4` in a container limited to 4 CPUs and 6 GB. Output 704 MB: `bioformats2raw.layout` 3, image in `0/` with axes `t, c, z, y, x`, level 0 shape `[1, 4, 25, 2048, 2048]`, chunks `[1, 1, 1, 1024, 1024]` (4 chunks per plane), uint16 Blosc lz4, 4 resolution levels. `omero.channels[].label` = `3-CY5`, `5-TMR`, `1-DAPI`, `7-TRANS` (as in the public OME-Zarr), level 0 scale `[1, 1, 0.20000000000000018, 1, 1]`: the z step is kept and there is no x/y pixel size, as in the source.
- A companion `.ome` with its BinaryOnly OME-TIFFs staged beside it is accepted when the companion is the file given to bioformats2raw (synthetic data from `tests/data/make_synthetic_companion.py`): the channel names and PhysicalSizeX/Y/Z appear in `0/.zattrs`. The nf-core module passes its whole `image` input to the command line, so it is patched (`modules/nf-core/bioformats2raw/bioformats2raw.diff`) to open the first staged file when several are staged; the ingest workflow puts the companion first.

## The authors' mRNA counts in the processed data

Checked on 2026-12-03 over `http://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/` (listings, the CSVs, and two `.mat` files read on the Factory host with SciPy; nothing committed).

- **Per-cell counts exist; per-image counts are not stored directly.** Each dataset folder has `#3_Results/`: `Result_<dataset>_RNA_{TMR,CY5}_{total,nuclear,cytoplasm}.csv` and `Results_<dataset>.mat`. Each CSV has one column per time point (`0min` … `55min`, plus an empty `NaNmin`) and one row per cell (5,000 rows, padded with empty values). A cell's value is its mRNA count. `Results_<dataset>.mat` holds the same tables (`RNA_TMR.tot/nuc/cyto`, `RNA_CY5.*`, 5000 × 17), `timepoints`, and `Cells`, the number of cells per time point (Exp1_rep1: 1930, 1131, 750, 996, 743, 1250, 542, …). There is no image column.
- `#2_Analyzed_images/` has, per raw image, `M_Lab_<image>.mat` (cell label image `cells` 2048×2048, `trans_plane`, `CellImage`, `CellInfo`), `M_Lab_<image>_Cells.tif`, `M_Lab_<image>_trans_plane.tif` and `M_Lab_<image>_CellInfo.csv` (one row per cell: centroid, axes, area). They hold cell segmentations, not spot counts.
- **Per-image totals can be reconstructed** by splitting a time point's column into consecutive blocks of each image's cell count (`CellInfo.csv` rows), in image-number order. Evidence: Exp1_rep1 10 min has 542 cells in `Cells`, and the four 10 min images' `CellInfo.csv` files have 118 + 137 + 129 + 158 = 542 rows. The order within the column is inferred from this match, not documented by the authors. On that reading, `Exp1_rep1_10min_im1` (IDR 4496770, the tutorial image) has TMR total **3,056** mRNA over 118 cells (rows 0–117); im2–im4 have 2,171, 2,923 and 3,800. These are cell-segmented counts from the authors' 3D analysis, so they are a correlate of, not the same quantity as, a 2D single-plane spot count.

## The ingested study (all 337 images)

Produced by run `smfishquant-ingest-full-2` (<https://cloud.seqera.io/orgs/scidev/workspaces/testing/watch/2vfl6qoQ8dzZNP>, commit `a29be61`) under `s3://scidev-playground-permanent/smfishquant/idr0047/`. Checked on 2026-12-03 on the Factory host with `aws s3 ls --recursive --summarize` and metadata reads (`0/.zattrs` and `0/0/.zarray` of every image).

- **Images**: 337 in 5 datasets, as in the manifest: Exp1_rep1 63, Exp1_rep2 64, Exp2_rep1 72, Exp2_rep2 71, Exp2_rep3 67 (`raw/<dataset>/*.tif` counts and samplesheet rows). `assets/samplesheet_idr0047.csv` is a copy of `samplesheet.csv`; its 337 image IDs, datasets, time points and replicates equal `assets/idr0047_manifest.tsv`, and it includes 4496763 and 4496770.
- **Dimensions**: every image is uint16, 2048 × 2048, 4 channels, level 0 chunks `[1, 1, 1, 1024, 1024]`, 4 resolution levels. **The number of z planes varies**: 25 in 260 images, 26 in 69 (all 67 of Exp2_rep3 and 2 of Exp2_rep1), 28 in 1 (4496796) and 32 in 7 (Exp1_rep1, e.g. 4496759, 4496779, 4496780, 4496802, 4496804). Every image has z = 10 and a maximum projection over z is well defined, but the projection covers a different depth for these images.
- **Channel names**: `3-CY5`, `5-TMR`, `1-DAPI`, `7-TRANS` in every image (`omero.channels[].label`), as in the public OME-Zarr and the raw Micro-Manager metadata.
- **Physical sizes**: level 0 scale `[1, 1, 0.20000000000000018, 1, 1]` (t, c, z, y, x) in every image: z step 0.2 µm, no x/y pixel size (the source has none).
- 4496763 spot check: `zarr/4496763.ome.zarr/0/.zattrs` has the labels above with `5-TMR` at channel index 1, axes `t, c, z, y, x` (z in `micrometer`), z scale 0.2; `0/0/.zarray` shape `[1, 4, 25, 2048, 2048]`, Blosc lz4.

### Size

| What                                  | Bytes           | TB (10¹²) | Objects |
| ------------------------------------- | --------------- | --------- | ------- |
| Raw TIFFs (`raw/`)                    | 286,911,373,743 | 0.287     | 337     |
| OME-Zarr (`zarr/`)                    | 252,587,970,292 | 0.253     | 561,099 |
| Raw + OME-Zarr                        | 539,499,344,035 | 0.539     |         |
| README estimate for the raw study     |                 | 0.3–0.4   |         |
| IDR study file (docs/requirements.md) |                 | 0.055     |         |

The raw study is 0.287 TB, slightly under the README's estimate of 0.3–0.4 TB, which assumed 25 z planes in every image. IDR's 0.055 TB is about a fifth of the real size. Each raw TIFF is 0.84–1.07 GB. Each converted image takes about 0.75 GB in about 1,665 objects, so the zarr is 88 % of the raw size.
