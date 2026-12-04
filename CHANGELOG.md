# nf-core/smfishquant: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - [2026-12-03]

Initial release of nf-core/smfishquant, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- `Run nf-test` workflow runs on GitHub-hosted `ubuntu-latest` runners instead of nf-core's self-hosted RunsOn labels, which do not exist outside the nf-core organisation
- Ingest mode (`--mode ingest`): copy raw idr0047 images from EBI (nf-core `aria2`), convert them to OME-Zarr (nf-core `bioformats2raw`, patched for companion files) and write an analysis samplesheet; samplesheet of the 337 raw images (`assets/samplesheet_idr0047_raw.csv`, `bin/make_idr0047_samplesheet.py`)
- `OMEZARR_READPLANE` local module: reads one channel of an OME-Zarr (s3, https or local) as one z-plane or a max projection over z, fetching only the needed chunks and logging bytes read; `tests/remote/main.nf` remote check
- Create verification fixtures and Galaxy-tool expected outputs for idr0047 planes ([#2](https://github.com/adamrtalbot/smfishquant/pull/2))
- `--mode full`: ingest and analysis in one run; the analysis reads each Zarr from its `bioformats2raw` task output, so it never waits on the `publishDir` copy to `<outdir>/zarr`
- `test_full` runs `--mode full` on two public idr0047 raw TIFFs (`assets/idr0047_manifest_test_full.tsv`) into the user's `--outdir`, with no credentials for reading; verified by real runs (credential-free on the host, and `smfishquant-test_full-verify-1` on Platform)
- `test_full_ingest` profile: ingests two public idr0047 raw TIFFs into the user's `--outdir`; every ingest run now logs the follow-up analysis command for the samplesheet it wrote; verified on Platform (`smfishquant-test_full_ingest-verify-1`, then analysis on its samplesheet, spot TSVs byte-identical to `test_full`)
- All 337 idr0047 images ingested to a private bucket (run `smfishquant-ingest-full-2`); the optional `test_full_idr0047` profile reads its samplesheet, copied to `assets/samplesheet_idr0047.csv`
- Samplesheet schema (`image_id`, `zarr`, `dataset`, `timepoint`, `replicate`), image and spot detection parameters, a placeholder workflow, test profiles, CI and nf-test tests
- `--zarr_anon` (anonymous `s3://` reads) and `--zarr_mount` (turn off the read-only bind mount of local OME-Zarr paths; always off on `k8s`) parameters; `OMEZARR_READPLANE` applies `anon` to `s3://` only and fails on a missing local path with a message that names the fixes
- Usage section "Where the OME-Zarr can live": local, S3, HPC and Kubernetes setups with examples, tested status and limits
- `--skip_zarr_check` and a head-node preflight check that `<zarr>/.zattrs` exists for each samplesheet row: a missing `s3://` or `https://` location stops the run early, a missing local path only warns
- `DETECT_SPOTS` subworkflow (plane reader, CLAHE, LoG spot detection, label image, overlay) called from the main workflow; per-image outputs published under `<outdir>/<image_id>/` through the workflow `output` block; `test` profile runs on `tests/data/fixture.ome.zarr`; relative `zarr` paths resolve against the samplesheet directory

### `Fixed`

- pre-commit: `trailing-whitespace` and `end-of-file-fixer` skip the committed full-size evidence data (`docs/evidence/**/*.tsv|json`), as they already skip `tests/data/`; the spot summary TSVs have trailing empty fields that the hook was stripping;
- Local modules (Galaxy CLAHE, spot detection, points2label, overlay and `OMEZARR_READPLANE`) run their scripts through the `template` directive, so `nextflow.enable.moduleBinaries` is no longer set and no `resources/usr/bin` remains; the scripts need no Wave, and tool versions are reported through `versions.yml`
- `OMEZARR_READPLANE` reads OME-Zarr written by bioformats2raw: the `typesize` key of its Blosc compressor config, which numcodecs 0.15 rejects, is dropped on read; full-size verification on all 337 images and the public EBI zarr in `docs/full_size_report.md`
- Ingest: at most 6 EBI downloads at a time with 2 connections each, and up to 3 retries, because `ftp.ebi.ac.uk` refused connections when all downloads started at once

### `Dependencies`

### `Deprecated`
