# adamrtalbot/smfishquant

[![Open in GitHub Codespaces](https://img.shields.io/badge/Open_In_GitHub_Codespaces-black?labelColor=grey&logo=github)](https://github.com/codespaces/new/adamrtalbot/smfishquant)
[![GitHub Actions CI Status](https://github.com/adamrtalbot/smfishquant/actions/workflows/nf-test.yml/badge.svg)](https://github.com/adamrtalbot/smfishquant/actions/workflows/nf-test.yml)
[![GitHub Actions Linting Status](https://github.com/adamrtalbot/smfishquant/actions/workflows/linting.yml/badge.svg)](https://github.com/adamrtalbot/smfishquant/actions/workflows/linting.yml)
[![nf-test](https://img.shields.io/badge/unit_tests-nf--test-337ab7.svg)](https://www.nf-test.com)

[![Nextflow](https://img.shields.io/badge/version-%E2%89%A526.04.0-green?style=flat&logo=nextflow&logoColor=white&color=%230DC09D&link=https%3A%2F%2Fnextflow.io)](https://www.nextflow.io/)
[![nf-core template version](https://img.shields.io/badge/nf--core_template-4.2.2-green?style=flat&logo=nfcore&logoColor=white&color=%2324B064&link=https%3A%2F%2Fnf-co.re)](https://github.com/nf-core/tools/releases/tag/4.2.2)
[![run with conda](http://img.shields.io/badge/run%20with-conda-3EB049?labelColor=000000&logo=anaconda)](https://docs.conda.io/en/latest/)
[![run with docker](https://img.shields.io/badge/run%20with-docker-0db7ed?labelColor=000000&logo=docker)](https://www.docker.com/)
[![run with singularity](https://img.shields.io/badge/run%20with-singularity-1d355c.svg?labelColor=000000)](https://sylabs.io/docs/)
[![Launch on Seqera Platform](https://img.shields.io/badge/Launch%20%F0%9F%9A%80-Seqera%20Platform-%234256e7)](https://cloud.seqera.io/launch?pipeline=https://github.com/adamrtalbot/smfishquant)

## Introduction

**adamrtalbot/smfishquant** counts single-molecule RNA FISH (smFISH) spots and segments nuclei in microscopy images. It is for imaging scientists and core facilities who need per-image counts across many images, such as the 337 images of the IDR study idr0047. The pipeline reads each image from OME-Zarr, a chunked format that can sit in object storage, and fetches only the chunks of the one plane it analyses. It can also convert raw microscope images to OME-Zarr first. It runs the code of the Galaxy image analysis tools, so its results match Galaxy's.

<img src="docs/images/smfishquant_metro_map.svg" alt="Metro map of smfishquant: convert raw images (copy URLs, convert to OME-Zarr, write samplesheet_zarr.csv), then read a plane and run CLAHE, then spot detection (find, label, overlay) and nuclei segmentation (smooth, threshold, label, measure), then spot and nuclei tables and a MultiQC report with samples.csv." width="100%">

## Quick start

1. Install [Nextflow](https://www.nextflow.io/docs/latest/getstarted.html#installation) (26.04 or later) and [Docker](https://docs.docker.com/engine/installation/).
2. Run the `test` profile. It reads a small OME-Zarr that ships with the pipeline and needs no image downloads:

   ```bash
   nextflow run adamrtalbot/smfishquant -r <release> -profile test,docker --outdir results
   ```

   From a checkout of the repository, use `nextflow run .` instead.

3. Open `results/multiqc/multiqc_report.html` and `results/samples.csv`.

To also try the public `test_full` profile, which downloads two idr0047 raw images (about 0.84 GB each), use `-profile test_full,docker`.

## What comes in

A samplesheet with one row per image. Each row has exactly one of `zarr` (an OME-Zarr location: a local path, `s3://` or `https://`) or `raw` (a raw microscope image that the pipeline converts to OME-Zarr first). The optional `analysis` column is `spots` (the default) or `nuclei`.

```csv
image_id,zarr,raw,dataset,timepoint,replicate,analysis
Exp1_rep1_0min_im1,s3://bucket/idr0047/4496763.zarr,,idr0047,0min,1,spots
Exp1_rep1_10min_im1,,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,idr0047,10min,1,spots
image85-H-01-00,,https://zenodo.org/records/14205500/files/image85-H-01-00.tif,bbbc014,,,nuclei
```

```bash
nextflow run adamrtalbot/smfishquant -r <release> -profile docker --input samplesheet.csv --outdir results
```

[docs/usage.md](docs/usage.md) describes the columns, where the OME-Zarr can live and the main parameters. Give pipeline parameters on the command line or with `-params-file`, not in a `-c` config file.

## The two analyses

**Spot detection** reads one plane of each image (a channel at one z position, or the maximum over z) and equalises its contrast with CLAHE. It then detects spots with a Laplacian-of-Gaussian filter, draws a label image from them and outlines them on an overlay. It follows the Galaxy Training Network tutorial "2D spot detection".

**Nuclei segmentation** reads one plane, equalises its contrast and smooths it with a Gaussian filter. It then thresholds the plane with Otsu's method, labels the connected objects and measures each one. It follows WorkflowHub workflow 1259.

## What comes out

Each analysed image gets a folder `results/<image_id>/` with its spot table or nuclei features, label images (TIFF and OME-Zarr) and, for spot detection, an overlay PNG. A run also writes:

- `samples.csv`: one row per image with its metadata and the paths of its result files.
- `summary/spot_summary.tsv` and `summary/nuclei_summary.tsv`: one row per image.
- `multiqc/multiqc_report.html`: the MultiQC report.
- `samplesheet_zarr.csv`: the converted OME-Zarr locations, which a later run can read as `--input`.

With `--convert_only`, the pipeline converts raw rows, writes `samplesheet_zarr.csv` and stops.

## Documentation

- [docs/usage.md](docs/usage.md): samplesheet, parameters, executors and troubleshooting.
- [docs/output.md](docs/output.md): every output file.
- Parameters: run `nextflow run adamrtalbot/smfishquant -r <release> --help`, or read [nextflow_schema.json](nextflow_schema.json).
- [Known limits](docs/usage.md#known-limits): what the pipeline does not do, and how its counts compare with published ones.
- [CITATIONS.md](CITATIONS.md): references for the tools and data.
- [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md): how to contribute.

Open an issue at [github.com/adamrtalbot/smfishquant/issues](https://github.com/adamrtalbot/smfishquant/issues) for questions and bug reports.
