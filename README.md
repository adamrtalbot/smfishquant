<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/nf-core-smfishquant_logo_dark.png">
    <img alt="nf-core/smfishquant" src="docs/images/nf-core-smfishquant_logo_light.png">
  </picture>
</h1>

[![Open in GitHub Codespaces](https://img.shields.io/badge/Open_In_GitHub_Codespaces-black?labelColor=grey&logo=github)](https://github.com/codespaces/new/nf-core/smfishquant)
[![GitHub Actions CI Status](https://github.com/nf-core/smfishquant/actions/workflows/nf-test.yml/badge.svg)](https://github.com/nf-core/smfishquant/actions/workflows/nf-test.yml)
[![GitHub Actions Linting Status](https://github.com/nf-core/smfishquant/actions/workflows/linting.yml/badge.svg)](https://github.com/nf-core/smfishquant/actions/workflows/linting.yml)[![AWS CI](https://img.shields.io/badge/CI%20tests-full%20size-FF9900?labelColor=000000&logo=Amazon%20AWS)](https://nf-co.re/smfishquant/results)[![Cite with Zenodo](http://img.shields.io/badge/DOI-10.5281/zenodo.XXXXXXX-1073c8?labelColor=000000)](https://doi.org/10.5281/zenodo.XXXXXXX)
[![nf-test](https://img.shields.io/badge/unit_tests-nf--test-337ab7.svg)](https://www.nf-test.com)

[![Nextflow](https://img.shields.io/badge/version-%E2%89%A526.04.0-green?style=flat&logo=nextflow&logoColor=white&color=%230DC09D&link=https%3A%2F%2Fnextflow.io)](https://www.nextflow.io/)
[![nf-core template version](https://img.shields.io/badge/nf--core_template-4.2.2-green?style=flat&logo=nfcore&logoColor=white&color=%2324B064&link=https%3A%2F%2Fnf-co.re)](https://github.com/nf-core/tools/releases/tag/4.2.2)
[![run with conda](http://img.shields.io/badge/run%20with-conda-3EB049?labelColor=000000&logo=anaconda)](https://docs.conda.io/en/latest/)
[![run with docker](https://img.shields.io/badge/run%20with-docker-0db7ed?labelColor=000000&logo=docker)](https://www.docker.com/)
[![run with singularity](https://img.shields.io/badge/run%20with-singularity-1d355c.svg?labelColor=000000)](https://sylabs.io/docs/)
[![Launch on Seqera Platform](https://img.shields.io/badge/Launch%20%F0%9F%9A%80-Seqera%20Platform-%234256e7)](https://cloud.seqera.io/launch?pipeline=https://github.com/nf-core/smfishquant)

[![Get help on Slack](http://img.shields.io/badge/slack-nf--core%20%23smfishquant-4A154B?labelColor=000000&logo=slack)](https://nfcore.slack.com/channels/smfishquant)[![Follow on Bluesky](https://img.shields.io/badge/bluesky-%40nf__core-1185fe?labelColor=000000&logo=bluesky)](https://bsky.app/profile/nf-co.re)[![Follow on Mastodon](https://img.shields.io/badge/mastodon-nf__core-6364ff?labelColor=FFFFFF&logo=mastodon)](https://mstdn.science/@nf_core)[![Watch on YouTube](http://img.shields.io/badge/youtube-nf--core-FF0000?labelColor=000000&logo=youtube)](https://www.youtube.com/c/nf-core)

## Introduction

**nf-core/smfishquant** is a bioinformatics pipeline that ...

**nf-core/smfishquant** detects and counts single-molecule RNA FISH (smFISH) spots in microscopy images read directly from OME-Zarr in object storage. It is a Nextflow port of the Galaxy Training Network workflow "2D spot detection". The requirements are in [docs/requirements.md](docs/requirements.md).

One samplesheet decides what runs: rows with an OME-Zarr (`zarr`) are analysed, rows with a raw image (`raw`) are converted to OME-Zarr and then analysed, and one samplesheet can mix both. Every run writes `<outdir>/samplesheet_zarr.csv`, which a later run can read as `--input`. `--convert_only` stops after converting raw rows and writing it. `-profile test_full` converts and analyses two public idr0047 raw images into your own `--outdir`. It needs no credentials and no Seqera Platform: anyone can run it. See [docs/usage.md](docs/usage.md).

> [!NOTE]
> This is a skeleton: the analysis stages are being added. The main workflow currently reads the samplesheet and runs a placeholder per image.

1. Read the samplesheet (one row per image, with the OME-Zarr location)
2. Placeholder for the per-image spot detection stages
3. Present results ([`MultiQC`](http://multiqc.info/))

## Usage

> [!NOTE]
> If you are new to Nextflow and nf-core, please refer to [this page](https://nf-co.re/docs/get_started/environment_setup/overview) on how to set-up Nextflow. Make sure to [test your setup](https://nf-co.re/docs/get_started/run-your-first-pipeline) with `-profile test` before running the workflow on actual data.

First, prepare a samplesheet with one row per image:

`samplesheet.csv`:

```csv
image_id,zarr,raw,dataset,timepoint,replicate
Exp1_rep1_0min_im1,s3://bucket/idr0047/4496763.zarr,,idr0047,0min,1
Exp1_rep1_10min_im1,,http://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,idr0047,10min,1
```

Each row has exactly one of `zarr` (analyse) and `raw` (convert, then analyse).

See [docs/usage.md](docs/usage.md) for the columns and the spot detection parameter sets. The OME-Zarr can be a local path, an `https://` or `s3://` URL, an HPC shared directory or a Kubernetes PVC: see [Where the OME-Zarr can live](docs/usage.md#where-the-ome-zarr-can-live).

Now, you can run the pipeline using:

```bash
nextflow run nf-core/smfishquant \
   -profile <docker/singularity/.../institute> \
   --input samplesheet.csv \
   --outdir <OUTDIR>
```

> [!WARNING]
> Please provide pipeline parameters via the CLI or Nextflow `-params-file` option. Custom config files including those provided by the `-c` Nextflow option can be used to provide any configuration _**except for parameters**_; see [docs](https://nf-co.re/docs/running/run-pipelines#using-parameter-files).

For more details and further functionality, please refer to the [usage documentation](https://nf-co.re/smfishquant/usage) and the [parameter documentation](https://nf-co.re/smfishquant/parameters).

## Pipeline output

Each analysed image gets a folder `<outdir>/<image_id>/` with its spot table, label image (TIFF and OME-Zarr), overlay and plane-reader record. `<outdir>/samples.csv` lists one row per analysed image with its samplesheet metadata, the OME-Zarr it was read from and the absolute paths of its result files. `<outdir>/summary/spot_summary.tsv` and the MultiQC report summarise the run.

To see the results of an example test run with a full size dataset refer to the [results](https://nf-co.re/smfishquant/results) tab on the nf-core website pipeline page.
For more details about the output files and reports, please refer to the
[output documentation](https://nf-co.re/smfishquant/output).

## Credits

nf-core/smfishquant was originally written by Pipeline Factory.

We thank the following people for their extensive assistance in the development of this pipeline:

<!-- TODO nf-core: If applicable, make list of people who have also contributed -->

## Contributions and Support

If you would like to contribute to this pipeline, please see the [contributing guidelines](docs/CONTRIBUTING.md).

For further information or help, don't hesitate to get in touch on the [Slack `#smfishquant` channel](https://nfcore.slack.com/channels/smfishquant) (you can join with [this invite](https://nf-co.re/join/slack)).

## Citations

<!-- TODO nf-core: Add citation for pipeline after first release. Uncomment lines below and update Zenodo doi and badge at the top of this file. -->
<!-- If you use nf-core/smfishquant for your analysis, please cite it using the following doi: [10.5281/zenodo.XXXXXX](https://doi.org/10.5281/zenodo.XXXXXX) -->

<!-- TODO nf-core: Add bibliography of tools and data used in your pipeline -->

An extensive list of references for the tools used by the pipeline can be found in the [`CITATIONS.md`](CITATIONS.md) file.

You can cite the `nf-core` publication as follows:

> **The nf-core framework for community-curated bioinformatics pipelines.**
>
> Philip Ewels, Alexander Peltzer, Sven Fillinger, Harshil Patel, Johannes Alneberg, Andreas Wilm, Maxime Ulysse Garcia, Paolo Di Tommaso & Sven Nahnsen.
>
> _Nat Biotechnol._ 2020 Feb 13. doi: [10.1038/s41587-020-0439-x](https://dx.doi.org/10.1038/s41587-020-0439-x).
