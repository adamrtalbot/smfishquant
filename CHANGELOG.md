# nf-core/smfishquant: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - [2026-12-03]

Initial release of nf-core/smfishquant, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- `<outdir>/samples.csv`: an index with one row per analysed image (`image_id,dataset,timepoint,replicate,zarr,io,spots,labels_tif,labels_zarr,overlay`), written by the workflow `output` block. File columns are absolute published paths; an image without spots has empty `labels_tif`, `labels_zarr` and `overlay` cells; `--convert_only` writes no index. The per-image files keep their names and folders
- `Run nf-test` workflow runs on GitHub-hosted `ubuntu-latest` runners instead of nf-core's self-hosted RunsOn labels, which do not exist outside the nf-core organisation
- Raw rows: a samplesheet row with a `raw` image is copied from EBI (nf-core `aria2`) if remote, converted to OME-Zarr (nf-core `bioformats2raw`, patched for companion files) and analysed; every run writes `<outdir>/samplesheet_zarr.csv`; samplesheet of the 337 raw images (`assets/samplesheet_idr0047_raw.csv`, `bin/make_idr0047_samplesheet.py`)
- `OMEZARR_READPLANE` local module: reads one channel of an OME-Zarr (s3, https or local) as one z-plane or a max projection over z, fetching only the needed chunks and logging bytes read; `tests/remote/main.nf` remote check
- Create verification fixtures and Galaxy-tool expected outputs for idr0047 planes ([#2](https://github.com/adamrtalbot/smfishquant/pull/2))
- Raw rows are analysed in the same run: the analysis reads each Zarr from its `bioformats2raw` task output, so it never waits on the `publishDir` copy to `<outdir>/zarr`
- `test_full` converts and analyses two public idr0047 raw TIFFs (`assets/samplesheet_test_full.csv`) into the user's `--outdir`, with no credentials for reading; not yet run with the per-row samplesheet interface
- `--convert_only`: stop after converting raw rows and writing `<outdir>/samplesheet_zarr.csv`; it only stops the pipeline early
- All 337 idr0047 images converted to a private bucket; the optional `test_full_idr0047` profile reads its samplesheet, copied to `assets/samplesheet_idr0047.csv`
- Samplesheet schema (`image_id`, `zarr`, `dataset`, `timepoint`, `replicate`), image and spot detection parameters, a placeholder workflow, test profiles, CI and nf-test tests
- `--zarr_anon` (anonymous `s3://` reads) and `--zarr_mount` (turn off the read-only bind mount of local OME-Zarr paths; always off on `k8s`) parameters; `OMEZARR_READPLANE` applies `anon` to `s3://` only and fails on a missing local path with a message that names the fixes
- Usage section "Where the OME-Zarr can live": local, S3, HPC and Kubernetes setups with examples, tested status and limits
- `--skip_zarr_check` and a head-node preflight check that `<zarr>/.zattrs` exists for each samplesheet row: a missing `s3://` or `https://` location stops the run early, a missing local path only warns
- `DETECT_SPOTS` subworkflow (plane reader, CLAHE, LoG spot detection, label image, overlay) called from the main workflow; per-image outputs published under `<outdir>/<image_id>/` through the workflow `output` block; `test` profile runs on `tests/data/fixture.ome.zarr`; relative `zarr` paths resolve against the samplesheet directory

### `Changed`

- The samplesheet has a new `raw` column, and each row has exactly one of `zarr` and `raw`. The rows decide what runs: zarr rows are analysed, raw rows are converted and then analysed. Existing zarr-only samplesheets stay valid.

### `Removed`

Old commands that break, with their new equivalents:

- `--mode` (`analysis`, `ingest`, `full`): `--mode analysis` is a plain run on zarr rows; `--mode ingest` is `--convert_only`; `--mode full` is a samplesheet with raw rows.
- `--ingest_manifest`, `--ingest_source`, `--ingest_images`: put the full URL of each raw file in the `raw` column; select images by choosing rows.
- The TSV manifests (`assets/idr0047_manifest.tsv`, `assets/idr0047_manifest_test_full.tsv`) and `assets/schema_ingest_manifest.json`: use `assets/samplesheet_idr0047_raw.csv` and `assets/samplesheet_test_full.csv`.
- `-profile test_full_ingest`: use `-profile test_full --convert_only`.
- The ingest versions file `pipeline_info/nf_core_smfishquant_ingest_software_versions.yml` is no longer written: versions of all tools are in the single `pipeline_info/` versions file. The written samplesheet is `<outdir>/samplesheet_zarr.csv`.

### `Fixed`

- pre-commit: `trailing-whitespace` and `end-of-file-fixer` skip the committed full-size evidence data (`docs/evidence/**/*.tsv|json`), as they already skip `tests/data/`; the spot summary TSVs have trailing empty fields that the hook was stripping;
- Local modules (Galaxy CLAHE, spot detection, points2label, overlay and `OMEZARR_READPLANE`) run their scripts through the `template` directive, so `nextflow.enable.moduleBinaries` is no longer set and no `resources/usr/bin` remains; the scripts need no Wave, and tool versions are reported through `versions.yml`
- `OMEZARR_READPLANE` reads OME-Zarr written by bioformats2raw: the `typesize` key of its Blosc compressor config, which numcodecs 0.15 rejects, is dropped on read; full-size verification on all 337 images and the public EBI zarr in `docs/full_size_report.md`
- Ingest: at most 6 EBI downloads at a time with 2 connections each, and up to 3 retries, because `ftp.ebi.ac.uk` refused connections when all downloads started at once

### `Dependencies`

### `Deprecated`
