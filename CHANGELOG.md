# nf-core/smfishquant: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - [2026-12-03]

Initial release of nf-core/smfishquant, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- Ingest mode (`--mode ingest`): copy raw idr0047 images from EBI (nf-core `aria2`), convert them to OME-Zarr (nf-core `bioformats2raw`, patched for companion files) and write an analysis samplesheet; manifest of the 337 raw images (`assets/idr0047_manifest.tsv`, `bin/make_idr0047_manifest.py`)
- `OMEZARR_READPLANE` local module: reads one channel of an OME-Zarr (s3, https or local) as one z-plane or a max projection over z, fetching only the needed chunks and logging bytes read; `tests/remote/main.nf` remote check
- Create verification fixtures and Galaxy-tool expected outputs for idr0047 planes ([#2](https://github.com/adamrtalbot/smfishquant/pull/2))
- Samplesheet schema (`image_id`, `zarr`, `dataset`, `timepoint`, `replicate`), image and spot detection parameters, a placeholder workflow, test profiles, CI and nf-test tests

### `Fixed`

### `Dependencies`

### `Deprecated`
