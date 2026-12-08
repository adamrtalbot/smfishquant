# adamrtalbot/smfishquant

[![Open in GitHub Codespaces](https://img.shields.io/badge/Open_In_GitHub_Codespaces-black?labelColor=grey&logo=github)](https://github.com/codespaces/new/adamrtalbot/smfishquant)
[![GitHub Actions CI Status](https://github.com/adamrtalbot/smfishquant/actions/workflows/nf-test.yml/badge.svg)](https://github.com/adamrtalbot/smfishquant/actions/workflows/nf-test.yml)
[![GitHub Actions Linting Status](https://github.com/adamrtalbot/smfishquant/actions/workflows/linting.yml/badge.svg)](https://github.com/adamrtalbot/smfishquant/actions/workflows/linting.yml)[![Cite with Zenodo](http://img.shields.io/badge/DOI-10.5281/zenodo.XXXXXXX-1073c8?labelColor=000000)](https://doi.org/10.5281/zenodo.XXXXXXX)
[![nf-test](https://img.shields.io/badge/unit_tests-nf--test-337ab7.svg)](https://www.nf-test.com)

[![Nextflow](https://img.shields.io/badge/version-%E2%89%A526.04.0-green?style=flat&logo=nextflow&logoColor=white&color=%230DC09D&link=https%3A%2F%2Fnextflow.io)](https://www.nextflow.io/)
[![nf-core template version](https://img.shields.io/badge/nf--core_template-4.2.2-green?style=flat&logo=nfcore&logoColor=white&color=%2324B064&link=https%3A%2F%2Fnf-co.re)](https://github.com/nf-core/tools/releases/tag/4.2.2)
[![run with conda](http://img.shields.io/badge/run%20with-conda-3EB049?labelColor=000000&logo=anaconda)](https://docs.conda.io/en/latest/)
[![run with docker](https://img.shields.io/badge/run%20with-docker-0db7ed?labelColor=000000&logo=docker)](https://www.docker.com/)
[![run with singularity](https://img.shields.io/badge/run%20with-singularity-1d355c.svg?labelColor=000000)](https://sylabs.io/docs/)
[![Launch on Seqera Platform](https://img.shields.io/badge/Launch%20%F0%9F%9A%80-Seqera%20Platform-%234256e7)](https://cloud.seqera.io/launch?pipeline=https://github.com/adamrtalbot/smfishquant)

## Introduction

**adamrtalbot/smfishquant** finds and counts single-molecule RNA FISH (smFISH) spots in microscopy images, and segments and counts nuclei. Each samplesheet row picks one of the two analyses. It reads each image from OME-Zarr, a chunked format that can sit in object storage, and fetches only the chunks of the one plane it analyses. The spot detection does the same steps as the Galaxy Training Network tutorial "2D spot detection", and the nuclei segmentation the same steps as WorkflowHub workflow 1259, with the same Galaxy tool code.

It is for imaging scientists and core facilities who count transcripts per cell or per image across many images, such as the 337 images of the IDR study idr0047.

You give it a samplesheet. Each row is one image: an OME-Zarr location (a local path, `s3://` or `https://`), or a raw microscope image that the pipeline first converts to OME-Zarr. One samplesheet can mix both.

You get back, for each spot image, a spot table, a label image (TIFF and OME-Zarr) and an overlay PNG with the spots outlined. For each nuclei image you get a label image of the nuclei and a table of per-nucleus features. The run also writes one summary table per analysis with a row per image, a MultiQC report, and `samplesheet_zarr.csv`, which a later run can use as `--input`.

<img src="docs/images/smfishquant_metro_map.svg" alt="Metro map of smfishquant: convert raw images (copy URLs, convert to OME-Zarr, write samplesheet_zarr.csv), then read a plane and run CLAHE, then spot detection (find, label, overlay) and nuclei segmentation (smooth, threshold, label, measure), then spot and nuclei tables and a MultiQC report with samples.csv." width="100%">

The map is drawn from [`docs/images/smfishquant_metro_map.mmd`](docs/images/smfishquant_metro_map.mmd). Regenerate it with nf-metro 3.3.0: `pip install nf-metro==3.3.0`, then `nf-metro render docs/images/smfishquant_metro_map.mmd -o docs/images/smfishquant_metro_map.svg`.

1. Convert raw images (rows with a `raw` column):
   1. Copy files at `http(s)://` or `ftp://` URLs ([`wget`](https://www.gnu.org/software/wget/)). Files at `s3://` URLs or local paths are read in place.
   2. Convert each image to OME-Zarr ([`bioformats2raw`](https://github.com/glencoesoftware/bioformats2raw)).
2. Detect spots in every image whose `analysis` is `spots` (the default):
   1. Read one plane (a channel at one z position, or the maximum over z) from the OME-Zarr.
   2. Equalise its contrast with CLAHE (Galaxy `2d_histogram_equalization`).
   3. Detect spots (Galaxy `spot_detection_2d`).
   4. Draw a label image from the spots (Galaxy `points2labelimage`).
   5. Outline the spots on the CLAHE plane (Galaxy `overlay_images`).
3. Segment nuclei in every image whose `analysis` is `nuclei`:
   1. Read one plane from the OME-Zarr.
   2. Equalise its contrast with CLAHE (Galaxy `2d_histogram_equalization`).
   3. Smooth it with a Gaussian filter (Galaxy `2d_simple_filter`).
   4. Threshold it with Otsu's method (Galaxy `2d_auto_threshold`).
   5. Label the connected objects (Galaxy `binary2labelimage`).
   6. Measure each object (Galaxy `2d_feature_extraction`).
4. Report: one summary table of spot counts and intensities, one of nuclei counts and sizes, and a MultiQC report ([`MultiQC`](http://multiqc.info/)).

With `--convert_only`, the pipeline stops after step 1 and writes `samplesheet_zarr.csv`.

## Quick start

1. Install [Nextflow](https://www.nextflow.io/docs/latest/getstarted.html#installation) (26.04 or later) and [Docker](https://docs.docker.com/engine/installation/).
2. Run the test profile. It uses a small image in the repository and needs no image downloads:

   ```bash
   nextflow run adamrtalbot/smfishquant -profile test,docker --outdir ./results
   ```

3. Open `results/multiqc/multiqc_report.html` and `results/summary/spot_summary.tsv`. Then run your own samplesheet, as shown below.

See [docs/usage.md](docs/usage.md) for every option and [docs/output.md](docs/output.md) for every output file.

## Usage

> [!NOTE]
> If you are new to Nextflow and nf-core, please refer to [this page](https://nf-co.re/docs/get_started/environment_setup/overview) on how to set-up Nextflow. Make sure to [test your setup](https://nf-co.re/docs/get_started/run-your-first-pipeline) with `-profile test` before running the workflow on actual data.

First, prepare a samplesheet with one row per image:

`samplesheet.csv`:

```csv
image_id,zarr,raw,dataset,timepoint,replicate,analysis
Exp1_rep1_0min_im1,s3://bucket/idr0047/4496763.zarr,,idr0047,0min,1,spots
Exp1_rep1_10min_im1,,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,idr0047,10min,1,spots
image85-H-01-00,,https://zenodo.org/records/14205500/files/image85-H-01-00.tif,bbbc014,,,nuclei
```

Each row has exactly one of `zarr` (analyse) and `raw` (convert, then analyse). The optional `analysis` column is `spots` (the default) or `nuclei`.

See [docs/usage.md](docs/usage.md) for the columns and the spot detection parameter sets. The OME-Zarr can be a local path, an `https://` or `s3://` URL, an HPC shared directory or a Kubernetes PVC: see [Where the OME-Zarr can live](docs/usage.md#where-the-ome-zarr-can-live).

Now, you can run the pipeline using:

```bash
nextflow run adamrtalbot/smfishquant \
   -profile <docker/singularity/.../institute> \
   --input samplesheet.csv \
   --outdir <OUTDIR>
```

> [!WARNING]
> Please provide pipeline parameters via the CLI or Nextflow `-params-file` option. Custom config files including those provided by the `-c` Nextflow option can be used to provide any configuration _**except for parameters**_; see [docs](https://nf-co.re/docs/running/run-pipelines#using-parameter-files).

For more details and further functionality, please refer to the [usage documentation](docs/usage.md) and the [parameter documentation](nextflow_schema.json).

## Pipeline output

Each analysed image gets a folder `<outdir>/<image_id>/` with its spot table or nuclei features, label image (TIFF and OME-Zarr), overlay (spots only) and plane-reader record. `<outdir>/samples.csv` lists one row per analysed image with its samplesheet metadata, the OME-Zarr it was read from and the absolute paths of its result files. `<outdir>/summary/spot_summary.tsv`, `<outdir>/summary/nuclei_summary.tsv` and the MultiQC report summarise the run.

For more details about the output files and reports, see the [output documentation](docs/output.md).

## Credits

adamrtalbot/smfishquant was originally written by Pipeline Factory.

## Contributions and Support

If you would like to contribute to this pipeline, please see the [contributing guidelines](docs/CONTRIBUTING.md).

For further information or help, don't hesitate to open an issue at [github.com/adamrtalbot/smfishquant/issues](https://github.com/adamrtalbot/smfishquant/issues).

## Citations

<!-- If you use adamrtalbot/smfishquant for your analysis, please cite it using the following doi: [10.5281/zenodo.XXXXXX](https://doi.org/10.5281/zenodo.XXXXXX) -->

An extensive list of references for the tools used by the pipeline can be found in the [`CITATIONS.md`](CITATIONS.md) file.

You can cite the `nf-core` publication as follows:

> **The nf-core framework for community-curated bioinformatics pipelines.**
>
> Philip Ewels, Alexander Peltzer, Sven Fillinger, Harshil Patel, Johannes Alneberg, Andreas Wilm, Maxime Ulysse Garcia, Paolo Di Tommaso & Sven Nahnsen.
>
> _Nat Biotechnol._ 2020 Feb 13. doi: [10.1038/s41587-020-0439-x](https://dx.doi.org/10.1038/s41587-020-0439-x).
