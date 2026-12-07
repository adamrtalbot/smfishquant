# adamrtalbot/smfishquant: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - [2026-12-03]

Initial release of adamrtalbot/smfishquant, created with the [nf-core](https://nf-co.re/) template.

### `Changed`

- Renamed the pipeline org from nf-core to adamrtalbot: `adamrtalbot/smfishquant` in the manifest, `.nf-core.yml`, schemas, banners, GitHub templates and docs. The pipeline is hosted at github.com/adamrtalbot/smfishquant and is not an nf-core release. `manifest.defaultBranch` is `main`.

### `Added`

- Nuclei segmentation (`SEGMENT_NUCLEI`), chosen per samplesheet row by the new optional `analysis` column (`spots`, the default, or `nuclei`): CLAHE, Gaussian filter, Otsu threshold, connected-component labelling and per-object features, following WorkflowHub workflow 1259. The OMERO upload and annotation steps and ImageJ Analyze Particles are not reproduced.
- Parameters `--nuclei_channel` (`Channel 0`), `--nuclei_z` (0), `--nuclei_gaussian_sigma` (3.0), `--nuclei_threshold_offset` (0), `--nuclei_otsu_nbins` (256), `--nuclei_connectivity` (2) and `--nuclei_min_size` (0)
- Per-image nuclei outputs `<image_id>.labels.tif`, `<image_id>.labels.ome.zarr` and `<image_id>.features.tsv`; `summary/nuclei_summary.tsv`; a "Nuclei summary" MultiQC section; `samples.csv` gains the columns `analysis` and `features`
- Spot detection per image (`DETECT_SPOTS`): plane reading from OME-Zarr (`OMEZARR_READPLANE`), CLAHE, LoG spot detection, label image and overlay, reproducing the Galaxy "2D spot detection" tools; per-image outputs under `<outdir>/<image_id>/`
- `OMEZARR_READPLANE` reads one channel of an OME-Zarr (`s3://`, `https://` or local) as one z-plane or a maximum projection over z, fetching only the chunks it needs and logging bytes read
- Samplesheet schema (`image_id`, `zarr`, `raw`, `dataset`, `timepoint`, `replicate`); relative paths resolve against the samplesheet directory
- Raw rows: a raw image is copied (nf-core `wget`) if remote, converted to OME-Zarr (nf-core `bioformats2raw`) and analysed in the same run
- Every run writes `<outdir>/samplesheet_zarr.csv`, which a later run can read as `--input`
- `<outdir>/samples.csv`: one row per analysed image (`image_id,dataset,timepoint,replicate,zarr,io,spots,labels_tif,labels_zarr,overlay`) with absolute paths to its published files; images without spots have empty `labels_tif`, `labels_zarr` and `overlay` cells; not written with `--convert_only`
- `--convert_only`: stop after converting raw rows and writing `<outdir>/samplesheet_zarr.csv`
- `--zarr_anon` (anonymous `s3://` reads), `--zarr_mount` (bind mount for local OME-Zarr paths) and `--skip_zarr_check` (preflight check that each `zarr` exists)
- `test_full` profile: two public idr0047 raw images, no credentials needed; optional `test_full_idr0047` profile for all 337 converted images in a private bucket
- Samplesheet of the 337 idr0047 raw images (`assets/samplesheet_idr0047_raw.csv`)
- Usage section on where the OME-Zarr can live (local, S3, HPC, Kubernetes)

### `Changed`

- Each samplesheet row has exactly one of `zarr` and `raw`; the rows decide what runs. Existing zarr-only samplesheets stay valid.
- Remote raw files are copied with nf-core `wget` instead of nf-core `aria2`: one connection per file, at most 6 at a time, and a download that cannot connect in 20 s or stalls for 60 s fails and is retried after a pause, instead of hanging for about 10 min per attempt

### `Removed`

Old commands that break, with their new equivalents:

- `--mode analysis`: a plain run on zarr rows; `--mode ingest`: `--convert_only`; `--mode full`: a samplesheet with raw rows.
- `--ingest_manifest`, `--ingest_source`, `--ingest_images`: put the full URL of each raw file in the `raw` column; select images by choosing rows.
- `assets/idr0047_manifest.tsv`, `assets/idr0047_manifest_test_full.tsv` and `assets/schema_ingest_manifest.json`: use `assets/samplesheet_idr0047_raw.csv` and `assets/samplesheet_test_full.csv`.
- `-profile test_full_ingest`: use `-profile test_full --convert_only`.
- `pipeline_info/nf_core_smfishquant_ingest_software_versions.yml`: all tool versions are in the single `pipeline_info/` versions file.

Removed from docs/: the development records (run log, verification notes, full-size report, data facts, Galaxy tool notes) and the `evidence/` folder; their user-facing content is in `docs/usage.md` and `docs/output.md`.

### `Fixed`

- `OMEZARR_READPLANE` reads OME-Zarr written by bioformats2raw (its Blosc `typesize` key is dropped on read)
- Raw image downloads: at most 6 at a time, with retries, because `ftp.ebi.ac.uk` refuses many parallel connections

### `Dependencies`

### `Deprecated`
