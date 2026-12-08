# adamrtalbot/smfishquant: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - [2026-12-03]

First release of adamrtalbot/smfishquant. It counts single-molecule RNA FISH spots and segments nuclei in microscopy images that it reads from OME-Zarr.

### `Added`

- Spot detection, following the Galaxy Training Network tutorial "2D spot detection": read one plane (a channel at one z position, or the maximum over z), CLAHE, Laplacian-of-Gaussian spot detection, a label image and an overlay for each image. The pipeline runs the code of the Galaxy tools from BMCV galaxy-image-analysis.
- Nuclei segmentation, following WorkflowHub workflow 1259: CLAHE, Gaussian filter, Otsu threshold, connected-component labelling and per-nucleus features for each image.
- A samplesheet with one row per image. Each row has one of `zarr` (an OME-Zarr location: local path, `s3://` or `https://`) or `raw` (a raw image that the pipeline converts to OME-Zarr first), and an optional `analysis` column (`spots` or `nuclei`). One samplesheet can mix both.
- Reads only the chunks of the plane it analyses, and logs the bytes read.
- Conversion of raw images with `bioformats2raw`, after copying remote files with `wget`.
- `--convert_only` stops after conversion. Every run writes `samplesheet_zarr.csv`, which a later run can use as `--input`.
- Workflow outputs: one folder per image, `samples.csv`, `summary/spot_summary.tsv`, `summary/nuclei_summary.tsv` and a MultiQC report.
- Profiles `test` (offline, a small OME-Zarr in the repository) and `test_full` (two public idr0047 raw images), and a samplesheet of the 337 idr0047 raw images.

### Known limits

The pipeline analyses one plane per image per run. Spot counts correlate only moderately with the published idr0047 mRNA counts. It has run locally and on AWS, and not on other schedulers. See [Known limits](docs/usage.md#known-limits) for the full list.
