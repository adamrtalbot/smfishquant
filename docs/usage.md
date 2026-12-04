# nf-core/smfishquant: Usage

## :warning: Please read this documentation on the nf-core website: [https://nf-co.re/smfishquant/usage](https://nf-co.re/smfishquant/usage)

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

nf-core/smfishquant detects smFISH spots in 2D planes of OME-Zarr images. Tests tagged `remote` (they read remote data) live in `*.remote.nf.test` files and are excluded from CI and from default local `nf-test` runs; run one by path.

## Samplesheet input

The samplesheet is a comma-separated file with a header row and one row per image.

```bash
--input '[path to samplesheet file]'
```

```csv title="samplesheet.csv"
image_id,zarr,dataset,timepoint,replicate
Exp1_rep1_0min_im1,https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr,idr0047,0min,1
local_image,/data/local_image.zarr,,,
```

| Column      | Description                                                                                            |
| ----------- | ------------------------------------------------------------------------------------------------------ |
| `image_id`  | Required. Unique image name, without spaces.                                                           |
| `zarr`      | Required. Location of the OME-Zarr image: an `s3://` or `https://` URL, or a local path. Never staged. |
| `dataset`   | Optional. Dataset name.                                                                                |
| `timepoint` | Optional. Time point, for example `0min`.                                                              |
| `replicate` | Optional. Replicate number (positive integer).                                                         |

Unknown columns are rejected. An [example samplesheet](../assets/samplesheet.csv) is provided with the pipeline.

A relative local `zarr` path is resolved against the directory of the samplesheet. [`assets/samplesheet_test.csv`](../assets/samplesheet_test.csv), which the `test` profile uses, points at `../tests/data/fixture.ome.zarr` this way (two rows on the same fixture). See [Where the OME-Zarr can live](#where-the-ome-zarr-can-live) for the supported locations and executors.

### OME-Zarr access parameters

- `--zarr_anon` (default `false`): read `s3://` URLs anonymously, without AWS credentials, for public buckets. `https://` URLs and local paths ignore it.
- `--zarr_mount` (default `true`): bind-mount an absolute local `zarr` path read-only into the plane reader's container (`--volume` for Docker and Podman, `--bind` for Singularity and Apptainer). Set `--zarr_mount false` if your site forbids user bind paths or the path is already visible in the container. The mount is always skipped on the Kubernetes (`k8s`) executor, where the OME-Zarr must be on a PVC under `k8s.storageMountPath`.

If a local path is not visible inside the task, the plane reader fails with a message that names the path and these fixes.

### Preflight check of the OME-Zarr locations

When the samplesheet is read, the head node checks that `<zarr>/.zattrs` exists for every row (one request per image, so 337 for idr0047). A missing `s3://` or `https://` location stops the run with an error that names the `image_id` and the URL. A missing local path only warns, because the compute nodes may not share the head node's file system: the path must be visible there (bind mount or PVC), or give a URL. The reader keeps its own `no .zattrs` error.

Limits: the check uses Nextflow's credential chain on the head node, while the task reads with fsspec and its own credentials, so they can disagree (private buckets, a head node without the compute role). If the check throws, or if `--zarr_anon` is set and an `s3://` location is missing, it only warns. Use `--skip_zarr_check` (default `false`) on offline head nodes or for large samplesheets.

## Where the OME-Zarr can live

The `zarr` column is never staged. A relative path is resolved against the samplesheet's directory (`resolveZarrLocation` in `subworkflows/local/utils_nfcore_smfishquant_pipeline/main.nf`). The `OMEZARR_READPLANE` module reads only the metadata and the chunks of one plane with fsspec.

| Setup                      | Location type                                | Executor                                      | What works                                                                                           | What to set                                                                                                              | Tested                                                                                                                                                                      |
| -------------------------- | -------------------------------------------- | --------------------------------------------- | ---------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. Local machine           | Absolute or relative path, `https://` URL    | local, with Docker, Podman or Conda           | Absolute paths are bind-mounted read-only (Docker, Podman). Conda has no container, so no mount.     | Nothing. `--zarr_mount false` turns the mount off.                                                                       | Docker with a relative path: `test` profile (CI). `https://` and Conda on a local executor: not run.                                                                        |
| 2. S3, including AWS Batch | `s3://` (public or private), `https://`      | AWS Batch, or any executor with network       | Private: credentials in the task environment, or the instance or task role. Local paths do not work. | Public bucket: `--zarr_anon`. Private bucket: nothing.                                                                   | Private `s3://` on AWS Batch: run `smfishquant-full-z10-2`. `https://` (public EBI OME-Zarr) on AWS Batch: run `smfishquant-ebi-4496763-z10-2`. Anonymous `s3://`: not run. |
| 3. HPC, shared directory   | Absolute path, visible on every compute node | Slurm, LSF, ... with Singularity or Apptainer | The path is bound read-only with `--bind`.                                                           | `--zarr_mount false` if the site restricts user bind paths and binds the directory itself (or `singularity.runOptions`). | Not run.                                                                                                                                                                    |
| 4. Kubernetes with a PVC   | Absolute path under `k8s.storageMountPath`   | `k8s`                                         | The mount is skipped automatically; the PVC is mounted into every task by Nextflow.                  | `k8s.storageClaimName` and `k8s.storageMountPath` (config file).                                                         | Not run.                                                                                                                                                                    |

Examples, one per setup:

```bash
# 1. Local: relative paths in the samplesheet resolve against its directory
nextflow run nf-core/smfishquant -profile docker --input samplesheet.csv --outdir results
# 1. Local with Conda: no mount
nextflow run nf-core/smfishquant -profile conda --input samplesheet.csv --outdir results

# 2. Public S3 bucket, anonymous. Private S3: drop --zarr_anon and provide AWS credentials or a role
nextflow run nf-core/smfishquant -profile docker --zarr_anon --input samplesheet_s3.csv --outdir s3://bucket/results

# 3. HPC: absolute paths in the samplesheet; add --zarr_mount false if the site binds the directory itself
nextflow run nf-core/smfishquant -profile singularity --input samplesheet_abs.csv --outdir results
```

```groovy title="k8s.config (setup 4)"
process.executor = 'k8s'
k8s.storageClaimName = 'smfish-pvc'
k8s.storageMountPath = '/workspace'
```

With the config above, the samplesheet `zarr` paths must sit under `/workspace`, for example `/workspace/idr0047/4496763.zarr`; run with `-c k8s.config`.

Limits:

- Zarr v2 (NGFF 0.4) only. The axes must end with `z,y,x` and include `c`.
- Azure (`az://`) and Google Cloud Storage (`gs://`) are not supported.
- `--zarr_anon` applies to `s3://` URLs only.
- A local path is only readable where the tasks run: do not use it on cloud executors.

Each image is processed independently: read the plane (only its chunks are fetched), CLAHE, LoG spot detection, label image, overlay. See [output](output.md) for the files.

## Image and spot detection parameters

`--channel` (default `TMR`) and `--z` (default `10`) select the plane. `--projection max` analyses the maximum projection over all z-planes instead and ignores `--z`.

Two spot detection parameter sets are documented. The defaults are the GTN tutorial values; the GTN workflow file values are selected on the command line.

| Parameter              | Tutorial (default) | GTN workflow file |
| ---------------------- | ------------------ | ----------------- |
| `--spot_filter`        | `LoG`              | `LoG`             |
| `--spot_scale_min`     | 1                  | 1                 |
| `--spot_scale_max`     | 2                  | 2                 |
| `--spot_abs_threshold` | 0.25               | 0.05              |
| `--spot_rel_threshold` | 0                  | 0                 |
| `--spot_boundary`      | 10                 | 5                 |

For example, to use the workflow file set: `--spot_abs_threshold 0.05 --spot_boundary 5`.

A plane with no detected spots gets an empty spot table and no label image or overlay (Galaxy `points2labelimage` rejects an empty table). This happens, for example, for the test fixture's TMR maximum projection with the tutorial values.

## Ingest mode

`--mode ingest` builds the OME-Zarr input of the analysis mode from raw images. It copies the raw files, converts each image to OME-Zarr with [bioformats2raw](https://github.com/glencoesoftware/bioformats2raw) (nf-core module `bioformats2raw`), and writes a samplesheet that the analysis mode accepts as `--input`. The default `--mode analysis` is the spot detection.

```bash
nextflow run nf-core/smfishquant -profile docker --mode ingest --outdir s3://scidev-playground-permanent/smfishquant/idr0047/
# a small run: two images
nextflow run nf-core/smfishquant -profile docker --mode ingest --ingest_images 4496763,4496770 --outdir ./ingest
# or the same with `-profile test_full_ingest,docker`; then run the analysis with --input ./ingest/samplesheet.csv
```

The ingest is a mode of the main pipeline, not a separate main script, because:

- Seqera Platform has one pipeline entry and one launch path for both, and Platform and nf-schema work on the root `main.nf`.
- One parameter schema, one set of lint and CI checks, one test setup and one container policy cover both.

`--input` is required in the analysis mode only. The ingest manifest is checked against `assets/schema_ingest_manifest.json` in the ingest mode only.

| Parameter           | Default                                                                        | Description                                                                                                                                                                                      |
| ------------------- | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `--ingest_manifest` | `assets/idr0047_manifest.tsv`                                                  | TSV, one row per image: `image_id`, `image_name`, `dataset`, `timepoint`, `replicate`, `companion`.                                                                                              |
| `--ingest_source`   | `http://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp` | Base of the manifest's `companion` paths. `http(s)://` or `ftp://`: each file is copied by a task (nf-core `aria2`, with retries). A local path or `s3://`: files are used in place, not copied. |
| `--ingest_images`   | all rows                                                                       | Comma-separated image IDs to ingest, for a small run.                                                                                                                                            |

`companion` is the file that bioformats2raw opens, relative to `--ingest_source`. If it is a `.companion.ome` file, the files its `TiffData`/`UUID FileName` elements name are fetched from the same folder and staged beside it (`tests/data/make_synthetic_companion.py` writes such an image). The idr0047 raw images are single Micro-Manager OME-TIFFs, so for them `companion` is the raw `.tif` itself: the study's companion `.ome` files describe only the processed images (see `docs/data_facts.md`).

`ARIA2` runs at most 6 downloads at a time with 2 connections each and retries a failed download up to 3 times (`conf/base.config`), because `ftp.ebi.ac.uk` refuses connections when hundreds of downloads start at once. The full idr0047 ingest takes about 1 h 40 min on AWS Batch. Its output is in a private bucket (see [the 337-image profile](#optional-337-images-from-a-private-bucket)); you can reproduce it in your own bucket with `--mode ingest --outdir s3://<your-bucket>/idr0047/`.

The default manifest lists the 337 raw idr0047 images in 5 datasets. `bin/make_idr0047_manifest.py` writes it from IDR's public JSON API (image IDs, which IDR's OMERO assigned on import) and checks it against the study annotations at a pinned commit of [IDR/idr0047-neuert-yeastmRNA](https://github.com/IDR/idr0047-neuert-yeastmRNA). Runs read the committed manifest and do not call the IDR API. `timepoint` and `replicate` come from the image and dataset names (`Exp2_rep3_10min_im1` → `10min`, `3`).

The samplesheet's `zarr` column points at `<outdir>/zarr/<image_id>.ome.zarr/0`: bioformats2raw writes its `bioformats2raw.layout` root group with the image (series 0) in `0/`. That image is NGFF 0.4 with axes `t, c, z, y, x`, channel names in `omero.channels[].label`, and physical sizes in the level scales where the source has them (idr0047 has a z step of 0.2 µm and no x/y pixel size). `--outdir` must be absolute or a URL; a relative path is made absolute.

## Full mode: ingest and analysis in one run

`--mode full` runs the ingest and then the analysis in the same run, with no second invocation and no samplesheet to write by hand. The manifest rows are copied, converted to `<outdir>/zarr/<image_id>.ome.zarr`, and the analysis reads each converted image from the output of its own `bioformats2raw` task (in the work directory, so the order is a channel dependency). It does not read `<outdir>/zarr`, because Nextflow does not order the `publishDir` copy before downstream tasks; the published copy is the one `samplesheet.csv` lists (`<outdir>/zarr/<image_id>.ome.zarr/0`) for later `--mode analysis` runs. Results are published as in the analysis mode, next to `zarr/`, `raw/` and `samplesheet.csv`. It takes the ingest parameters (`--ingest_manifest`, `--ingest_source`, `--ingest_images`) and the image and spot detection parameters; `--input` is ignored. `--mode ingest` and `--mode analysis` are unchanged.

A local `--outdir` is bind-mounted read-only into the plane reader's container, so on a cloud executor use an `s3://` `--outdir`.

## Test profiles

| Profile             | Mode       | Input                                                                                                     | Needs                         |
| ------------------- | ---------- | --------------------------------------------------------------------------------------------------------- | ----------------------------- |
| `test`              | `analysis` | two rows on the committed fixture (`assets/samplesheet_test.csv`)                                         | nothing (offline, used by CI) |
| `test_full`         | `full`     | two public idr0047 raw TIFFs (`assets/idr0047_manifest_test_full.tsv`: 4496763 and 4496770, 0.84 GB each) | a writable `--outdir`         |
| `test_full_ingest`  | `ingest`   | the same two public raw TIFFs, converted only                                                             | a writable `--outdir`         |
| `test_full_idr0047` | `analysis` | all 337 images already converted, in a private bucket                                                     | read access to that bucket    |

```bash
nextflow run nf-core/smfishquant -profile test_full,docker --outdir ./test_full_results
nextflow run nf-core/smfishquant -profile test_full,docker --outdir s3://<your-bucket>/smfishquant/test_full
```

`test_full` reads the two raw images anonymously over `http://ftp.ebi.ac.uk` (checked: the files answer `200 OK` without credentials), converts them with bioformats2raw into your `--outdir`, and detects spots on that Zarr. It was run end to end with no AWS credentials on the Factory host (about 3 min, 16 tasks) and on Seqera Platform (`smfishquant-test_full-verify-1`), both recorded in `docs/runs.md`; the 4496763 spot TSV is byte-identical to the one from the public OME-Zarr run. The offline `tests/full.nf.test` covers the wiring on synthetic data. It copies about 1.7 GB of raw TIFFs and writes about 1.4 GB of OME-Zarr plus the raw copies (`raw/`).

`test_full_ingest` is the two-step version: it only ingests the same two images (`--ingest_images 4496763,4496770` on the default manifest) into your `--outdir`, then prints the analysis command for the samplesheet it wrote:

```bash
nextflow run nf-core/smfishquant -profile test_full_ingest,docker --outdir ./ingest
nextflow run nf-core/smfishquant -profile docker --input ./ingest/samplesheet.csv --outdir ./results
```

Run on Platform as `smfishquant-test_full_ingest-verify-1` (4 tasks, 2-row samplesheet), followed by the analysis on that samplesheet (`smfishquant-test_full_ingest-analysis-verify-1`); its spot TSVs are byte-identical to the `test_full` ones (`docs/runs.md`).

It has not been run end to end through this profile yet (the verification is recorded in `docs/runs.md` once done); the same pair ran as `smfishquant-ingest-smoke-1` on Seqera Platform (9 min 42 s, 1.68 GB downloaded, about 1.47 GB of OME-Zarr written). Every `--mode ingest` run prints this follow-up command in its log.

### Quick remote-streaming demo

To run the analysis alone on the one idr0047 image that is public as OME-Zarr (only the chunks of one plane are read, about 6 MB):

```bash
nextflow run nf-core/smfishquant -profile docker --input assets/samplesheet_ebi_4496763.csv --outdir ./ebi_results
```

### Optional: 337 images from a private bucket

`-profile test_full_idr0047` runs the analysis on all 337 idr0047 images, converted by the ingest run `smfishquant-ingest-full-2` (`docs/runs.md`) into `s3://scidev-playground-permanent/smfishquant/idr0047/`. That bucket is private and is not made public, so the profile only works with read access to it. CI and `test_full` never use it. `assets/samplesheet_idr0047.csv` is a copy of its samplesheet. To get the same 337 images without access, run the full ingest from IDR into your own bucket (`--mode ingest --outdir s3://<your-bucket>/idr0047/`, about 1 h 40 min, 253 GB of OME-Zarr) and pass the `samplesheet.csv` it writes as `--input`.

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run nf-core/smfishquant --input ./samplesheet.csv --outdir ./results -profile docker
```

This will launch the pipeline with the `docker` configuration profile. See below for more information about profiles.

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run nf-core/smfishquant -profile docker -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
outdir: './results/'
genome: 'GRCh37'
<...>
```

You can also generate such `YAML`/`JSON` files via [nf-core/launch](https://nf-co.re/launch).

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull nf-core/smfishquant
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [nf-core/smfishquant releases page](https://github.com/nf-core/smfishquant/releases) and find the latest pipeline version - numeric only (eg. `1.3.1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.3.1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future. For example, at the bottom of the MultiQC reports.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing
  - Includes links to test data so needs no other parameters
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above (requires Nextflow `24.03.0-edge` or later).
- `conda`
  - A generic configuration profile to be used with [Conda](https://conda.io/docs/). Please only use Conda as a last resort i.e. when it's not possible to run the pipeline with Docker, Singularity, Podman, Shifter, Charliecloud, or Apptainer.

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

In some cases, you may wish to change the container or conda environment used by a pipeline steps for a particular tool. By default, nf-core pipelines use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects. However, in some cases the pipeline specified version maybe out of date.

To use a different container from the default container or conda environment specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues please send us a message on [Slack](https://nf-co.re/join/slack) on the [`#configs` channel](https://nfcore.slack.com/channels/configs).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
