# adamrtalbot/smfishquant: Usage

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

smfishquant finds and counts single-molecule RNA FISH (smFISH) spots, or segments and counts nuclei, in the requested 2D planes of each image in a samplesheet. The `analysis` column of each row chooses which. It reads the plane from OME-Zarr and fetches only the chunks it needs. Rows with a raw microscope image are converted to OME-Zarr first.

It is for imaging scientists and core facilities who count spots across many images. For each image you get a spot table, a label image and an overlay. Each run also writes a summary table, a MultiQC report and `samplesheet_zarr.csv`. See [output.md](output.md) for the files.

<img src="images/smfishquant_metro_map.svg" alt="Metro map of smfishquant: convert raw images (copy URLs, convert to OME-Zarr, write samplesheet_zarr.csv), then read a plane and run CLAHE, then spot detection (find, label, overlay) and nuclei segmentation (smooth, threshold, label, measure), then spot and nuclei tables and a MultiQC report with samples.csv." width="100%">

## What you need

- Nextflow 26.04 or later.
- A container engine: Docker, Podman, Singularity or Apptainer. Conda also works, but containers are more reproducible.
- Your images: OME-Zarr images that the tasks can reach (a local path, an `s3://`, `gs://` or `https://` URL), or raw images that Bio-Formats can read.

Terms used on this page:

- **OME-Zarr**: a folder (or object-store prefix) that holds a microscopy image as many small compressed files.
- **NGFF**: the OME "next-generation file format" specification that defines the OME-Zarr layout. The pipeline reads NGFF 0.4 (Zarr v2) and 0.5 (Zarr v3).
- **Plane**: one 2D image at a single channel, z position and time point, or the maximum projection over z, for example channel TMR at z = 10. Each plane is analysed and published on its own.
- **Chunk**: one stored piece of an OME-Zarr array. The pipeline fetches only the chunks of the planes it analyses.

## Samplesheet input

Give the samplesheet with `--input`. It is a CSV file with a header row and one row per image.

```bash
--input '[path to samplesheet file]'
```

Each row has exactly one of two location columns:

- `zarr`: an OME-Zarr image. The pipeline analyses it in place.
- `raw`: a raw image. The pipeline converts it to OME-Zarr in the work directory, then analyses it.

| Column                            | Description                                                                                                                                                 |
| --------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `image_id`                        | Required. A unique image name without spaces. Output folders are named after it.                                                                            |
| `zarr`                            | An OME-Zarr to analyse: an `s3://`, `gs://` or `https://` URL, or a local path. A relative path is resolved against the samplesheet's folder. Never copied. |
| `raw`                             | A raw image to convert: an `http(s)://`, `ftp://` or `s3://` URL, or a local path. URL-encode the URL (write `#` as `%23`).                                 |
| `dataset`                         | Optional. Dataset name. Also the folder of the copied raw file under `<outdir>/raw/`.                                                                       |
| `timepoint`                       | Optional. Time point, for example `0min`.                                                                                                                   |
| `replicate`                       | Optional. Replicate number, a positive integer.                                                                                                             |
| `analysis`                        | Optional. `spots` (default, also when empty) for smFISH spot detection, or `nuclei` for nuclei segmentation. Any other value is rejected.                   |
| `channel`, `z`, `t`, `projection` | Optional, spot rows only. Plane lists for the row, with items separated by `;`. See [Plane selection](#plane-selection).                                    |
| `nuclei_channel`, `nuclei_z`      | Optional, nuclei rows only. Plane lists for the row, with items separated by `;`. See [Nuclei segmentation](#nuclei-segmentation).                          |

The pipeline rejects unknown columns and rows with both or neither of `zarr` and `raw`. A spot row with `nuclei_channel` or `nuclei_z`, or a nuclei row with `channel`, `z`, `t` or `projection`, stops the run before any task starts.

A samplesheet of OME-Zarr images ([example](../assets/samplesheet.csv)):

```csv title="samplesheet_zarr.csv"
image_id,zarr,dataset,timepoint,replicate
Exp1_rep1_0min_im1,https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr,idr0047,0min,1
Exp1_rep1_0min_im2,s3://example-bucket/smfishquant/idr0047/example_im2.zarr,idr0047,0min,1
local_image,/data/smfishquant/local_image.zarr,,,
```

A samplesheet of raw images ([example](../assets/samplesheet_test_full.csv)):

```csv title="samplesheet_raw.csv"
image_id,raw,dataset,timepoint,replicate
4496763,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_0min_im1.tif,Exp1_rep1,0min,1
4496770,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,Exp1_rep1,10min,1
```

A mixed samplesheet. Leave the unused location column empty:

```csv title="samplesheet_mixed.csv"
image_id,zarr,raw,dataset,timepoint,replicate
Exp1_rep1_0min_im1,https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr,,idr0047,0min,1
Exp1_rep1_10min_im1,,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,Exp1_rep1,10min,1
```

### Raw rows

The pipeline downloads `http(s)://` and `ftp://` raw files and publishes the copies under `<outdir>/raw/<dataset>/`. It reads local and `s3://` raw files in place. bioformats2raw converts each raw image to OME-Zarr, and the spot detection reads that conversion from the work directory. The pipeline also publishes the conversion under `<outdir>/zarr/`.

For a `.companion.ome` file, the pipeline fetches the files it names from the same folder. The idr0047 raw images are single OME-TIFFs, so `raw` is the `.tif` file itself.

Downloads use one connection each, run at most 6 at a time and retry up to 3 times after a growing pause, because some servers (such as `ftp.ebi.ac.uk`) refuse hundreds of parallel connections. A download attempt fails if it cannot connect within 20 s or receives no data for 60 s.

## Quick start

Run the test profile first. It needs no network access to image data and finishes in a few minutes:

```bash
nextflow run adamrtalbot/smfishquant -profile test,docker --outdir ./results
```

Then run your own samplesheet:

```bash
nextflow run adamrtalbot/smfishquant -profile docker --input samplesheet.csv --outdir ./results
```

To analyse the one idr0047 image that is public as OME-Zarr (the pipeline reads about 6 MB of it):

```bash
nextflow run adamrtalbot/smfishquant -profile docker --input assets/samplesheet_ebi_4496763.csv --outdir ./ebi_results
```

## Where the OME-Zarr can live

The pipeline never copies a `zarr` location into the task. The plane reader opens it directly and fetches only the metadata and the chunks of one plane. So the location must be reachable from wherever the tasks run.

| Setup                    | Location                                     | Executor                          | What to set                                                                                            |
| ------------------------ | -------------------------------------------- | --------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Local machine            | Absolute or relative path, or `https://` URL | local, with a container engine    | Nothing. The pipeline bind-mounts absolute paths read-only into the container.                         |
| S3, including AWS Batch  | `s3://` or `https://` URL                    | AWS Batch, or any with network    | Public bucket: `--zarr_anon`. Private bucket: AWS credentials or an instance/task role.                |
| Google Cloud Storage     | `gs://` or `https://` URL                    | Google Batch, or any with network | Public bucket: `--zarr_anon`. Private bucket: `GOOGLE_APPLICATION_CREDENTIALS` or the metadata server. |
| HPC with a shared folder | Absolute path visible on every compute node  | Slurm, LSF, ... with Singularity  | Nothing, or `--zarr_mount false` if your site binds the folder itself.                                 |
| Kubernetes with a PVC    | Absolute path under `k8s.storageMountPath`   | `k8s`                             | `k8s.storageClaimName` and `k8s.storageMountPath` in a config file. The pipeline skips mounts.         |

Two parameters control access:

- `--zarr_anon` (default `false`): read `s3://` and `gs://` URLs without credentials, for public buckets. It has no effect on `https://` URLs or local paths. Without it, private buckets use the standard credential chains (AWS for `s3://`; `GOOGLE_APPLICATION_CREDENTIALS` or the metadata server for `gs://`). The pipeline passes no credentials itself.
- `--zarr_mount` (default `true`): bind-mount absolute local `zarr` paths read-only into the plane reader's container. Set it to `false` if your site forbids user bind paths or already makes the path visible.

Examples:

```bash
# Local: relative paths in the samplesheet resolve against its folder
nextflow run adamrtalbot/smfishquant -profile docker --input samplesheet.csv --outdir results

# Public S3 bucket, no credentials. For a private bucket, drop --zarr_anon and provide credentials
nextflow run adamrtalbot/smfishquant -profile docker --zarr_anon --input samplesheet_s3.csv --outdir s3://bucket/results

# HPC: absolute paths in the samplesheet
nextflow run adamrtalbot/smfishquant -profile singularity --input samplesheet_abs.csv --outdir results
```

```groovy title="k8s.config"
process.executor = 'k8s'
k8s.storageClaimName = 'smfish-pvc'
k8s.storageMountPath = '/workspace'
```

With this config, put the OME-Zarr images under `/workspace` (for example `/workspace/idr0047/4496763.zarr`) and run with `-c k8s.config`.

Before any task starts, the head node checks that each `zarr` location has a `.zattrs` (Zarr v2) or `zarr.json` (Zarr v3) file. A missing `s3://` or `https://` location stops the run. A `gs://` location is checked with an anonymous HTTPS request to `storage.googleapis.com`, without the nf-google plugin: 404 stops the run, while 401, 403 or a network error only warns because the bucket may be private and the task reads it with its own credentials. A missing local path only warns, because compute nodes may see a different file system. Use `--skip_zarr_check` for very large samplesheets or a head node without network access.

## Key parameters

The [parameter reference](../nextflow_schema.json) lists every parameter. These are the ones you will most often set.

### Plane selection

Each parameter takes a comma-separated list. The pipeline analyses every combination of the listed channels, z-planes, time points and projections: one plane each.

- `--channel` (default `TMR`): the channels to analyse, for example `TMR,CY5`. A label matches the OME-Zarr channel label exactly, or the label without a leading number and dash, so `TMR` selects `5-TMR`.
- `--z` (default `10`): the z-planes to analyse, counted from 0. Ranges are allowed: `0-4,10`.
- `--t` (default `0`): the time points to analyse, counted from 0, for images with a `t` axis. Ranges are allowed: `0-2,5`. An image without a `t` axis accepts only `0`.
- `--projection` (default `none`): `none` analyses each z-plane in `--z`. `max` analyses the maximum projection over all z-planes instead, one plane per channel and time point, and ignores `--z`. `none,max` does both.

Each plane is named `<channel>_z<z>_t<t>` or `<channel>_max_t<t>`, for example `TMR_z10_t0` or `TMR_max_t3`. Characters in a channel label other than letters, digits, `.` and `-` become `_`. Duplicates count once.

```bash
nextflow run adamrtalbot/smfishquant -profile docker --input samplesheet.csv --channel TMR,CY5 --z 8-12 --projection none,max --outdir ./results
```

A samplesheet row can set its own plane lists in the `channel`, `z`, `t` and `projection` columns, with items separated by `;` (`TMR;CY5`, `8-12;20`). A cell replaces the matching parameter for that row. Empty cells use the parameter.

```csv title="samplesheet_planes.csv"
image_id,zarr,channel,z,t,projection
im1,s3://bucket/im1.zarr,TMR;CY5,8-12,,
im2,s3://bucket/im2.zarr,,,,max
```

The plane columns follow the analysis of the row. Spot rows use `channel`, `z`, `t` and `projection`; nuclei rows use `nuclei_channel` and `nuclei_z`. A column of the other analysis is an error.

### Spot detection

The pipeline offers two parameter sets from the Galaxy training material. The defaults are the tutorial values. Select the workflow-file values on the command line with `--spot_abs_threshold 0.05 --spot_boundary 5`.

| Parameter              | Tutorial (default) | Workflow file |
| ---------------------- | ------------------ | ------------- |
| `--spot_filter`        | `LoG`              | `LoG`         |
| `--spot_scale_min`     | 1                  | 1             |
| `--spot_scale_max`     | 2                  | 2             |
| `--spot_abs_threshold` | 0.25               | 0.05          |
| `--spot_rel_threshold` | 0                  | 0             |
| `--spot_boundary`      | 10                 | 5             |

The tutorial values find few spots on idr0047. On image 4496770 (TMR, z = 10), they find 3 spots, and the workflow-file values find 1,076. The tutorial text reports 1,649 spots, a count that the stated settings do not reproduce. Across the 337 idr0047 images, the per-image counts correlate moderately with the authors' published mRNA counts (Pearson r about 0.5 at z = 10). Lower the threshold if you need more spots.

An image without spots gets an empty spot table and no label image or overlay.

### Output

- `--outdir`: where the pipeline publishes results. Use an absolute path or a URL. See [output](output.md) for what it contains.

## Nuclei segmentation

Rows with `analysis` set to `nuclei` are segmented instead of searched for spots. The steps follow [WorkflowHub workflow 1259](https://doi.org/10.48546/workflowhub.workflow.1259.1) (MIT) and run the scripts of the BMCV Galaxy tools: read one plane, CLAHE, Gaussian filter, Otsu threshold, label connected objects, measure each object. One samplesheet can mix `spots` and `nuclei` rows. Nuclei rows read time point 0.

The example uses a public image of [BBBC014](https://bbbc.broadinstitute.org/BBBC014) (Ljosa et al. 2012, doi:10.1038/nmeth.2083, CC BY 3.0), copied to [Zenodo record 14205500](https://zenodo.org/records/14205500) (CC BY 4.0). Use the `/records/` URL form: the `/api/.../content` form has no file extension and the conversion rejects it.

```csv title="samplesheet_nuclei.csv"
image_id,zarr,raw,dataset,timepoint,replicate,analysis
image85-H-01-00,,https://zenodo.org/records/14205500/files/image85-H-01-00.tif,bbbc014,,,nuclei
```

```bash
nextflow run adamrtalbot/smfishquant -profile docker --input samplesheet_nuclei.csv --outdir ./nuclei_results
```

The pipeline downloads the image, converts it to OME-Zarr, segments it and writes the results described in [output](output.md#nuclei-results).

| Parameter                   | Default     | Meaning                                                                     |
| --------------------------- | ----------- | --------------------------------------------------------------------------- |
| `--nuclei_channel`          | `Channel 0` | Channels to segment, comma-separated. They are matched like `--channel`.    |
| `--nuclei_z`                | 0           | Z-planes to segment, counted from 0, comma-separated, ranges allowed.       |
| `--nuclei_gaussian_sigma`   | 3.0         | Width (sigma, in pixels) of the Gaussian smoothing before thresholding.     |
| `--nuclei_threshold_offset` | 0           | Number added to the Otsu threshold.                                         |
| `--nuclei_otsu_nbins`       | 256         | Histogram bins used to find the Otsu threshold.                             |
| `--nuclei_connectivity`     | 2           | `1`: only side neighbours join one object; `2`: side and corner neighbours. |
| `--nuclei_min_size`         | 0           | Objects smaller than this many pixels are removed; `0` keeps every object.  |

The defaults are the values of the WorkflowHub workflow. The spot parameters (`--channel`, `--z`, `--t`, `--projection`, `--spot_*`) do not affect nuclei rows. A row can set `nuclei_channel` and `nuclei_z` cells with `;` between items.

Not reproduced from the WorkflowHub workflow: the OMERO upload and annotation steps, and ImageJ Analyze Particles. Objects are counted from the connected-component labels instead, so counts can differ from the ImageJ ones.

## Convert only

`--convert_only` stops the pipeline after it converts the raw rows. It publishes the OME-Zarr conversions and writes `<outdir>/samplesheet_zarr.csv`, but runs no spot detection or MultiQC. The written samplesheet lists every image, with `zarr` rows at their resolved location and converted rows under `<outdir>/zarr/`. Its plane columns hold the effective plane lists of each row: the row's own cells, else the plane parameters. A run with no plane flags on that file analyses the same planes.

Use it to convert once and analyse many times:

```bash
# Convert the 337 idr0047 raw images into your bucket
nextflow run adamrtalbot/smfishquant -profile docker --input assets/samplesheet_idr0047_raw.csv --convert_only --outdir s3://<your-bucket>/idr0047/

# Analyse them, with any plane or spot settings, without converting again
nextflow run adamrtalbot/smfishquant -profile docker --input s3://<your-bucket>/idr0047/samplesheet_zarr.csv --outdir ./results
```

Every run writes `samplesheet_zarr.csv`, not only `--convert_only` runs. Its paths point into the outdir, so move it with the outdir.

## Test profiles

| Profile             | Input                                                                                                  | Needs                                                     |
| ------------------- | ------------------------------------------------------------------------------------------------------ | --------------------------------------------------------- |
| `test`              | Two OME-Zarr rows on a small committed fixture ([samplesheet](../assets/samplesheet_test.csv))         | Nothing. Runs offline.                                    |
| `test_full`         | Two public idr0047 raw images, about 0.84 GB each ([samplesheet](../assets/samplesheet_test_full.csv)) | Network access and a writable `--outdir`. No credentials. |
| `test_full_idr0047` | All 337 idr0047 images, already converted, in a private bucket                                         | Read access to that bucket.                               |

`test_full` downloads the two raw images from `https://ftp.ebi.ac.uk`, converts them and detects spots. It copies about 1.7 GB and writes about 1.4 GB of OME-Zarr plus the raw copies. Add `--convert_only` to stop after conversion.

```bash
nextflow run adamrtalbot/smfishquant -profile test_full,docker --outdir ./test_full_results
```

To analyse all 337 images without access to the private bucket, convert them into your own bucket as shown in [Convert only](#convert-only).

## Performance

These figures are indicative. They come from the maintainers' own runs on AWS Batch and on a workstation.

- The task count is images × planes × steps. Each plane runs its own chain of tasks: 337 images × 4 channels is 1,348 spot chains. The pipeline does not throttle them, so set `process.maxForks`, `executor.queueSize` or an executor limit if your site needs one.
- Reading one plane fetches about 1 % of an image. One TMR plane of the public 4496763 OME-Zarr is about 5.8 MB of the 740 MB stored. A maximum projection reads the whole channel, about 20 % of the image.
- The public `test_full` profile takes about 3 minutes on a workstation with Docker and about 12 minutes on AWS Batch, including queueing.
- The converted 337-image idr0047 study takes about 0.25 TB in about 561,000 objects, about 0.75 GB per image. Converting all 337 images took under 2 hours on AWS Batch.

## How it relates to the Galaxy workflow

smfishquant ports the Galaxy Training Network tutorial [2D spot detection](https://training.galaxyproject.org/training-material/topics/imaging/tutorials/2D-spot-detection/tutorial.html) to Nextflow. It replaces the tutorial's image download with an OME-Zarr reader. Each later step runs the script of the Galaxy tool version that the training workflow uses: CLAHE (`2d_histogram_equalization`), spot detection (`spot_detection_2d`), label image (`points2labelimage`) and overlay (`overlay_images`). The test outputs match the outputs of the Galaxy tools' own code at those versions byte for byte. The software versions report lists the exact versions.

The test fixtures are cut from the public IDR study idr0047 (images 4496770 and 4496763).

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run adamrtalbot/smfishquant --input ./samplesheet.csv --outdir ./results -profile docker
```

Nextflow creates a `work` folder for intermediate files and a `.nextflow` folder and `.nextflow.log` file in the launch folder. Results go to `--outdir`.

To reuse the same parameters across runs, put them in a YAML or JSON file and pass it with `-params-file`:

```yaml title="params.yaml"
input: "./samplesheet.csv"
outdir: "./results/"
channel: "TMR"
z: 10
```

```bash
nextflow run adamrtalbot/smfishquant -profile docker -params-file params.yaml
```

> [!WARNING]
> Do not use `-c <file>` to set parameters. Use `-c` only for [resources, executors and tool arguments](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines).

### Updating the pipeline

Nextflow caches the pipeline code. Pull the latest version with:

```bash
nextflow pull adamrtalbot/smfishquant
```

### Reproducibility

Pin a release with `-r`, for example `-r 1.0.0`. The version appears in the MultiQC report and in `pipeline_info/`.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen. Pipeline parameters use a double hyphen.

### `-profile`

Choose configuration profiles, comma-separated, for example `-profile test,docker`. Later profiles override earlier ones. Without a container profile, every tool must be on your `PATH`, which is not recommended.

- Software: `docker`, `singularity`, `podman`, `shifter`, `charliecloud`, `apptainer`, `wave` (with one of the others), `conda`.
- Tests: `test`, `test_full`, `test_full_idr0047` (see [Test profiles](#test-profiles)).
- Institutional profiles from [nf-core/configs](https://github.com/nf-core/configs#documentation).

### `-resume`

Restart a run and reuse the results of tasks whose inputs have not changed. Give a run name to resume a specific run: `-resume [run-name]`. List run names with `nextflow log`.

### `-c`

Add a custom config file. See the [nf-core configuration docs](https://nf-co.re/docs/running/configuration/nextflow-for-your-system).

## Custom configuration

To change resources, containers or tool arguments, see the nf-core guides for [resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources), [tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) and [tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments).

## Running in the background

The Nextflow process must run until the pipeline finishes. Use `-bg` to detach it from your terminal, or run it inside `screen` or `tmux`. On some HPC systems you can also submit Nextflow itself as a cluster job.

## Nextflow memory requirements

Limit the memory of the Nextflow Java process by setting this in your shell profile:

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
