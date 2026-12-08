# adamrtalbot/smfishquant: Usage

smfishquant analyses one 2D plane of each image in a samplesheet. For each image it runs one of two analyses:

- **spot detection**: finds and counts single-molecule RNA FISH (smFISH) spots, as in the Galaxy Training Network tutorial [2D spot detection](https://training.galaxyproject.org/training-material/topics/imaging/tutorials/2D-spot-detection/tutorial.html).
- **nuclei segmentation**: finds, labels and measures nuclei, as in [WorkflowHub workflow 1259](https://doi.org/10.48546/workflowhub.workflow.1259.1).

The pipeline reads the plane from OME-Zarr and fetches only the chunks it needs. Raw microscope images are converted to OME-Zarr first. [output.md](output.md) describes the files it writes.

<img src="images/smfishquant_metro_map.svg" alt="Metro map of smfishquant: convert raw images (copy URLs, convert to OME-Zarr, write samplesheet_zarr.csv), then read a plane and run CLAHE, then spot detection (find, label, overlay) and nuclei segmentation (smooth, threshold, label, measure), then spot and nuclei tables and a MultiQC report with samples.csv." width="100%">

## What you need

1. Nextflow 26.04 or later.
2. A container engine: Docker, Podman, Singularity or Apptainer. Conda also works, but containers are more reproducible.
3. Your images, as OME-Zarr or as raw files that Bio-Formats can read.
4. A samplesheet that lists them (see [The samplesheet](#the-samplesheet)).

Terms used on this page:

- **OME-Zarr**: a folder, or an object-store prefix, that holds one microscopy image as many small compressed files.
- **NGFF**: the OME "next-generation file format" specification that defines the OME-Zarr layout. NGFF 0.4 uses Zarr v2 and NGFF 0.5 uses Zarr v3.
- **Plane**: one 2D image at a single channel, z position and time point, for example channel TMR at z = 10.
- **Chunk**: one stored piece of an OME-Zarr array. A plane is made of one or more chunks.

## The samplesheet

The samplesheet is a CSV file with a header row and one row per image. Pass it with `--input`.

Each row has exactly one location column filled in:

- `zarr`: an OME-Zarr image. The pipeline reads it where it is and never copies it.
- `raw`: a raw image. The pipeline converts it to OME-Zarr with bioformats2raw, then analyses the conversion.

| Column      | Required               | Description                                                                                                                                              |
| ----------- | ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `image_id`  | yes                    | Unique image name without spaces. Output folders are named after it.                                                                                     |
| `zarr`      | one of `zarr` or `raw` | OME-Zarr image group: an `s3://`, `gs://` or `https://` URL, or a local path. A relative path is resolved against the samplesheet's folder.              |
| `raw`       | one of `zarr` or `raw` | Raw image: an `https://`, `http://`, `ftp://` or `s3://` URL, or a local path. URL-encode the URL, for example write `#` as `%23`.                       |
| `dataset`   | no                     | Dataset name. Copies of downloaded raw files go to `<outdir>/raw/<dataset>/`.                                                                            |
| `timepoint` | no                     | Free-text time point label, for example `0min`. It is copied to the outputs and does not choose the time point that is read (see [`--t`](#which-plane)). |
| `replicate` | no                     | Replicate number, a positive integer.                                                                                                                    |
| `analysis`  | no                     | `spots` (spot detection, the default, also when empty) or `nuclei` (nuclei segmentation).                                                                |

The pipeline rejects unknown columns, duplicate `image_id` values and rows with both or neither of `zarr` and `raw`.

An OME-Zarr row:

```csv
image_id,zarr,dataset,timepoint,replicate
4496763,https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr,Exp1_rep1,0min,1
```

A raw-image row:

```csv
image_id,raw,dataset,timepoint,replicate
4496770,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,Exp1_rep1,10min,1
```

A nuclei row. It uses an image of [BBBC014](https://bbbc.broadinstitute.org/BBBC014) on Zenodo. Use the `/records/<id>/files/<name>` URL form: the conversion needs the file extension at the end of the URL.

```csv
image_id,raw,dataset,analysis
image85-H-01-00,https://zenodo.org/records/14205500/files/image85-H-01-00.tif,BBBC014,nuclei
```

A mixed samplesheet, with both location columns and both analyses. Leave unused cells empty:

```csv title="samplesheet_mixed.csv"
image_id,zarr,raw,dataset,timepoint,replicate,analysis
4496763,https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr,,Exp1_rep1,0min,1,spots
4496770,,https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif,Exp1_rep1,10min,1,spots
image85-H-01-00,,https://zenodo.org/records/14205500/files/image85-H-01-00.tif,BBBC014,,,nuclei
```

Example samplesheets in [`assets/`](../assets):

| File                                                                       | Contents                                                                                               |
| -------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| [samplesheet_test.csv](../assets/samplesheet_test.csv)                     | The `test` profile: a small committed OME-Zarr crop, listed twice.                                     |
| [samplesheet_ebi_4496763.csv](../assets/samplesheet_ebi_4496763.csv)       | One public idr0047 OME-Zarr over `https://`.                                                           |
| [samplesheet_test_full.csv](../assets/samplesheet_test_full.csv)           | The `test_full` profile: two public idr0047 raw images.                                                |
| [samplesheet_idr0047_raw.csv](../assets/samplesheet_idr0047_raw.csv)       | All 337 raw images of the IDR study idr0047.                                                           |
| [samplesheet_bbbc014.csv](../assets/samplesheet_bbbc014.csv)               | BBBC014 nuclei images from Zenodo (raw rows, `nuclei`).                                                |
| [samplesheet_gcs_example.csv](../assets/samplesheet_gcs_example.csv)       | A public `gs://` OME-Zarr 0.5 image (`nuclei`). Needs `--zarr_anon --nuclei_channel 'Channel 1'`.      |
| [samplesheet_ngff05_example.csv](../assets/samplesheet_ngff05_example.csv) | A public OME-Zarr 0.5 image over `https://`. Needs `--channel AF488-T2 --z 0`.                         |
| [samplesheet_idr0044a.csv](../assets/samplesheet_idr0044a.csv)             | A time-lapse OME-Zarr 0.4 image of idr0044A. Needs `--channel myr-tdTomato --z 494 --t 300`.           |
| [samplesheet.csv](../assets/samplesheet.csv)                               | A layout example with `https://`, `s3://` and local rows. Its `s3://` and local rows are placeholders. |

## Quick start

1. Run the test profile. It reads a small OME-Zarr committed with the pipeline, so it needs no network access to image data. It takes about a minute once the containers are pulled.

   ```bash
   nextflow run adamrtalbot/smfishquant -r <release> -profile test,docker --outdir results
   ```

   From a checkout of the repository, use `nextflow run .` instead of `nextflow run adamrtalbot/smfishquant -r <release>`.

2. Open `results/multiqc/multiqc_report.html` and `results/samples.csv`. [output.md](output.md) explains each file.

3. Run your own samplesheet:

   ```bash
   nextflow run adamrtalbot/smfishquant -r <release> -profile docker --input samplesheet.csv --outdir results
   ```

Other profiles:

| Profile             | What it runs                                                                                         | Needs                                                      |
| ------------------- | ---------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| `test`              | Spot detection on a 256 × 256 crop of one idr0047 image, listed twice.                               | Nothing. Runs offline.                                     |
| `test_full`         | Downloads two public idr0047 raw images (about 0.84 GB each), converts them and runs spot detection. | Network access to `https://ftp.ebi.ac.uk`. No credentials. |
| `test_full_idr0047` | Spot detection on all 337 idr0047 images, already converted, in a private S3 bucket.                 | Read access to that bucket.                                |

Without access to the private bucket, convert the 337 images into your own storage with [`--convert_only`](#convert-only) and [samplesheet_idr0047_raw.csv](../assets/samplesheet_idr0047_raw.csv).

## Where the OME-Zarr can live

The pipeline never copies a `zarr` location into the task. The plane reader opens it directly and fetches only the metadata and the chunks of one plane. So every task must be able to reach the location.

| Location                           | Typical executor               | What to set                                                                                                       |
| ---------------------------------- | ------------------------------ | ----------------------------------------------------------------------------------------------------------------- |
| Local path                         | local, with a container engine | Nothing. Absolute paths are mounted read-only into the container.                                                 |
| `s3://` URL                        | AWS Batch, or any with network | Public bucket: `--zarr_anon`. Private bucket: AWS credentials or a role in the task.                              |
| `gs://` URL                        | any with network               | Public bucket: `--zarr_anon`. Private bucket: Google credentials in the task (see [Known limits](#known-limits)). |
| `https://` URL                     | any with network               | Nothing.                                                                                                          |
| Shared folder on an HPC cluster    | Slurm, LSF or similar          | An absolute path that every compute node can see. Set `--zarr_mount false` if your site mounts the folder itself. |
| Kubernetes persistent volume (PVC) | `k8s`                          | `k8s.storageClaimName` and `k8s.storageMountPath` in a config file, and paths under the mount path.               |

Raw rows can be local paths or `https://`, `http://`, `ftp://` or `s3://` URLs. The pipeline downloads `http(s)://` and `ftp://` files with wget (one connection per file, at most 6 at a time, with retries) and uses local and `s3://` files without publishing a copy.

Both OME-Zarr formats are read. The reader finds the version in the data:

- **Zarr v2 / OME-Zarr 0.4**: the image group has a `.zattrs` file. bioformats2raw writes this format, so every converted raw image uses it.
- **Zarr v3 / OME-Zarr 0.5**: the image group has a `zarr.json` file. Sharded and unsharded arrays both work.

The image axes must include `c` and end with `z`, `y`, `x`. A leading `t` axis is allowed.

Before any task starts, the head node checks that each `zarr` location has a `.zattrs` or `zarr.json` file. A missing `s3://` or `https://` location stops the run. A missing local path only warns, because compute nodes may see a different file system. A `gs://` location is checked over anonymous HTTPS; a private bucket only warns. Use `--skip_zarr_check` for very large samplesheets or a head node without network access.

Kubernetes example:

```groovy title="k8s.config"
process.executor     = 'k8s'
k8s.storageClaimName = 'smfish-pvc'
k8s.storageMountPath = '/workspace'
```

Put the OME-Zarr images under `/workspace`, for example `/workspace/idr0047/4496763.zarr`, and run with `-c k8s.config`.

## Main parameters

Run `nextflow run adamrtalbot/smfishquant --help` for every parameter and its default.

### Which plane

These apply to spot detection rows.

| Parameter      | Default | Meaning                                                                                                                                     |
| -------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `--channel`    | `TMR`   | Channel to analyse, as an exact OME-Zarr channel label or the label without its leading number and dash (`TMR` selects `5-TMR` in idr0047). |
| `--z`          | `10`    | Z-plane to analyse, counted from 0; ignored when `--projection` is `max`.                                                                   |
| `--t`          | `0`     | Time point to analyse, counted from 0; leave at 0 for images without a time axis.                                                           |
| `--projection` | `none`  | `none` analyses the single plane given by `--z`; `max` analyses the maximum projection over all z-planes and ignores `--z`.                 |

Every spot row of a run uses the same plane settings.

### Spot detection

Spot detection runs CLAHE (contrast-limited adaptive histogram equalisation) on the plane, then a Laplacian of Gaussian (LoG) filter.

| Parameter              | Default | Meaning                                                                                             |
| ---------------------- | ------- | --------------------------------------------------------------------------------------------------- |
| `--spot_abs_threshold` | `0.25`  | Minimum filtered intensity for a peak to count as a spot; raise it to detect fewer, brighter spots. |
| `--spot_boundary`      | `10`    | Width in pixels of the image border in which spots are ignored.                                     |
| `--spot_scale_min`     | `1`     | Smallest spot size the filter looks for, as a Gaussian scale in pixels.                             |
| `--spot_scale_max`     | `2`     | Largest spot size the filter looks for, as a Gaussian scale in pixels.                              |
| `--spot_rel_threshold` | `0`     | Minimum peak height as a fraction of the brightest peak; 0 switches it off.                         |
| `--spot_filter`        | `LoG`   | Spot filter; only `LoG` (Laplacian of Gaussian) is available.                                       |

The defaults are the values in the tutorial text. The tutorial's Galaxy workflow file uses `--spot_abs_threshold 0.05 --spot_boundary 5`, which finds many more spots on idr0047. See [Known limits](#known-limits) before you compare counts.

### Nuclei segmentation

These apply to rows with `analysis` set to `nuclei`. The steps are: read one plane, CLAHE, Gaussian filter, Otsu threshold, label connected objects, measure each object. The defaults are the values of WorkflowHub workflow 1259.

| Parameter                   | Default     | Meaning                                                                                                                                |
| --------------------------- | ----------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `--nuclei_channel`          | `Channel 0` | Channel label of the nuclei stain, matched like `--channel`. bioformats2raw names the only channel of a one-channel image `Channel 0`. |
| `--nuclei_z`                | `0`         | Z-plane to segment, counted from 0.                                                                                                    |
| `--nuclei_gaussian_sigma`   | `3.0`       | Width in pixels of the Gaussian smoothing applied before thresholding.                                                                 |
| `--nuclei_threshold_offset` | `0`         | Number added to the automatic (Otsu) threshold; positive keeps only brighter pixels as nuclei.                                         |
| `--nuclei_otsu_nbins`       | `256`       | Number of histogram bins used to find the automatic (Otsu) threshold.                                                                  |
| `--nuclei_connectivity`     | `2`         | `1`: only side neighbours join one nucleus; `2`: side and corner neighbours.                                                           |
| `--nuclei_min_size`         | `0`         | Remove objects smaller than this many pixels; 0 keeps all objects.                                                                     |

Nuclei rows always read time point 0. `--channel`, `--z`, `--t`, `--projection` and the `--spot_*` parameters do not affect them.

The pipeline does not run the OMERO upload and annotation steps or ImageJ Analyze Particles of WorkflowHub workflow 1259. It counts objects from the labels instead.

### Access

| Parameter           | Default | Meaning                                                                                                                                                  |
| ------------------- | ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `--zarr_anon`       | `false` | Read `s3://` and `gs://` OME-Zarr images without credentials; turn this on for public buckets. No effect on `https://` and local paths.                  |
| `--zarr_mount`      | `true`  | Make local OME-Zarr folders visible (read-only) inside the container; turn it off if the path is already visible there or your site forbids bind mounts. |
| `--skip_zarr_check` | `false` | Skip the up-front check that each OME-Zarr in the samplesheet exists; use it for offline head nodes or very large samplesheets.                          |

Without `--zarr_anon`, the tasks use the standard credential chains: AWS for `s3://`, and `GOOGLE_APPLICATION_CREDENTIALS` or the metadata server for `gs://`. The pipeline passes no credentials itself.

### Output

`--outdir` is where the results go. Use an absolute path, or an `s3://` URL on cloud executors.

## Convert only

`--convert_only` converts the raw rows to OME-Zarr, writes `<outdir>/samplesheet_zarr.csv` and stops. It runs no analysis and writes no MultiQC report.

Use it to convert once and analyse many times:

```bash
# 1. Convert the 337 idr0047 raw images into your bucket
nextflow run adamrtalbot/smfishquant -r <release> -profile docker \
    --input assets/samplesheet_idr0047_raw.csv --convert_only --outdir s3://<your-bucket>/idr0047

# 2. Analyse them with any plane or spot settings, without converting again
nextflow run adamrtalbot/smfishquant -r <release> -profile docker \
    --input s3://<your-bucket>/idr0047/samplesheet_zarr.csv --outdir s3://<your-bucket>/idr0047_results
```

Every run writes `samplesheet_zarr.csv`, not only `--convert_only` runs. Its converted rows point into `<outdir>/zarr/`, so it is valid only while the outdir stays where it is.

## Running on other executors

The pipeline uses no executor-specific code. Choose the executor in a config file passed with `-c`, as for any Nextflow pipeline:

- **Cloud batch services** (AWS Batch, Google Batch, Azure Batch): use URLs in the samplesheet, not local paths, and a cloud `--outdir`. Azure Blob Storage (`az://`) is not supported for `zarr` rows.
- **HPC schedulers** (Slurm, LSF, PBS, SGE): use `-profile singularity` or `-profile apptainer` and absolute paths on a shared file system.
- **Kubernetes**: see the example in [Where the OME-Zarr can live](#where-the-ome-zarr-can-live).

[Known limits](#known-limits) lists which executors have been run.

## Performance and cost

These figures are indicative. They come from runs on AWS Batch and on a workstation.

- One z-plane reads about 1 % of an idr0047 image: about 5.8 MB of the 740 MB stored. A maximum projection reads the whole channel, about 20 % of the image.
- `test` takes about a minute on a workstation with Docker, once the containers are pulled.
- `test_full` takes about 3 minutes on a workstation and about 6 to 12 minutes on AWS Batch, including queueing. It costs a few US cents of compute.
- Spot detection on all 337 converted idr0047 images takes about 11 minutes on AWS Batch and costs about USD 1.
- Converting all 337 idr0047 raw images takes under 2 hours on AWS Batch and costs about USD 2. The converted study takes about 0.25 TB in about 561,000 objects, about 0.75 GB per image.
- Nuclei segmentation of 9 BBBC014 images, including download and conversion, takes about 10 minutes on AWS Batch.

The plane reader holds one full plane in memory. Spot detection time grows with the number of spots, because each spot is measured over the whole plane.

## Known limits

- **One plane per image per run.** Each image gives one plane: one channel at one z-plane (or the maximum projection over z) and one time point. All spot rows share `--channel`, `--z`, `--t` and `--projection`. All nuclei rows share `--nuclei_channel` and `--nuclei_z`. To analyse another channel or plane, run the pipeline again, for example on `samplesheet_zarr.csv`.
- **`--t` defaults to 0.** Time-lapse images are read at their first time point unless you set `--t`. The first frame can be empty: in idr0044A the plane at t = 0 is blank. Nuclei rows always read t = 0. The `timepoint` column is a label and does not change which time point is read.
- **Zarr v3 sharded arrays.** The reader fetches the shard index and then only the byte ranges of the inner chunks of the plane. When an inner chunk holds several channels, reading one channel downloads all of them: on one public `gs://` image this was the whole 92 MB shard. The reader also builds the whole level-0 plane in memory, so a very large plane can exceed the task memory. A 46,080 × 113,280 pixel plane was killed at 6 GB. The pipeline writes OME-Zarr only as Zarr v2 / OME-Zarr 0.4 (conversions and label images).
- **Private `gs://` buckets.** The reader uses gcsfs, which needs Google credentials inside the task: `GOOGLE_APPLICATION_CREDENTIALS` or a metadata server. The head-node check of a `gs://` location is anonymous, so for a private bucket it can only warn. Only public `gs://` data has been read.
- **Networks that block ports 80 and 21.** Some cloud networks block outbound TCP 80 (`http://`) and 21 (`ftp://`) from task machines while the head node is not blocked. This was seen on one AWS compute environment: every `http://` download stalled. Use `https://` URLs in `raw` rows; the example samplesheets do. `ftp.ebi.ac.uk` also refuses a share of single `https://` connections, and the downloader retries them.
- **Spot counts compared with the published idr0047 counts.** The defaults find 3 spots on idr0047 image 4496770 (TMR, z = 10). The workflow-file values find 1,076. The tutorial text reports 1,649 spots, which neither set reproduces. The study authors count mRNA per cell, not per image; their total for this image is about 3,000 over 118 cells. Across 270 idr0047 images that could be matched to the authors' per-image totals, the default counts correlate moderately with them: Pearson r 0.50 and Spearman 0.45 at z = 10; Pearson 0.23 and Spearman 0.53 for the maximum projection. Treat the counts as a relative measure, not as mRNA counts.
- **Nuclei counts compared with the published BBBC014 regions.** The nuclei output matches the Galaxy tools' own output exactly. It finds 8 to 11 % fewer objects than the ImageJ regions published with the Zenodo copy, because those regions were made without the CLAHE step.
- **Executors that have been run.** The pipeline has run locally with Docker, and on Seqera Platform with AWS Batch and with Seqera's AWS cloud compute. It has read `https://`, `s3://` and public `gs://` data. It has never been run on Google Batch, Azure Batch, Slurm or any other HPC scheduler, or Kubernetes. Those setups are described above but untested.

## Troubleshooting

Find the failed task's work directory in the error message or in `pipeline_info/execution_trace_<timestamp>.txt`, and read `.command.err` there.

**`OME-Zarr of image '<id>' not found at <location>: ...` or `no zarr.json or .zattrs at <location>: not an OME-Zarr image group`.**
The location does not point at an OME-Zarr image group. Check the `zarr` column for typos. Point it at the folder that holds `.zattrs` or `zarr.json`: for a bioformats2raw conversion that is `<name>.ome.zarr/0`, not `<name>.ome.zarr`. If a local path works on the head node but not in the task, see the next entry.

**`local OME-Zarr path '<path>' does not exist inside the task`.**
The task cannot see the path. Use an absolute path that every compute node can see, and keep `--zarr_mount true`. On Kubernetes, put the image on the PVC under `k8s.storageMountPath`. On cloud executors, use an `s3://`, `gs://` or `https://` URL.

**`channel '<name>' not found in omero.channels; valid labels: ...`.**
`--channel` (or `--nuclei_channel` for nuclei rows) matches no channel label. Use one of the labels in the message, or the label without its leading number and dash.

**`image has no t axis; --t must be 0` or `z=<n> out of range; valid z (0-based): 0-<max>`.**
The plane does not exist in that image. Set `--t`, `--z` or `--nuclei_z` within the range the message gives. Every spot row uses the same values, so split the samplesheet if your images differ.

**A `WGET` task fails with `failed: Connection timed out` or `failed: Connection refused` (exit status 4).**
The task machine cannot reach the server. Test from a compute node, not from the machine you launch from, for example with `curl -sS -o /dev/null --connect-timeout 10 -w '%{http_code}\n' <url>`. Use `https://` URLs if `http://` or `ftp://` time out. If `https://` fails too, ask the network owner to allow outbound traffic, or copy the raw files to storage the tasks can read and use those locations.

**`NoCredentialsError: Unable to locate credentials` or access denied on an `s3://` or `gs://` URL.**
For a public bucket, add `--zarr_anon`. For a private bucket, give the tasks credentials or a role that can read it, and do not set `--zarr_anon`.

Fix the samplesheet or parameters, then rerun with `-resume` to keep the tasks that finished.

## Running the pipeline

```bash
nextflow run adamrtalbot/smfishquant -r <release> -profile docker --input samplesheet.csv --outdir results
```

Nextflow creates a `work` folder for intermediate files, and a `.nextflow` folder and `.nextflow.log` file in the launch folder.

To reuse parameters, put them in a YAML or JSON file and pass it with `-params-file`:

```yaml title="params.yaml"
input: "./samplesheet.csv"
outdir: "./results/"
channel: "TMR"
z: 10
```

```bash
nextflow run adamrtalbot/smfishquant -r <release> -profile docker -params-file params.yaml
```

> [!WARNING]
> Do not set parameters with `-c <file>`. Use `-c` only for resources, executors and tool arguments.

Pin a release with `-r` so that a later run uses the same code. The version is in the MultiQC report and in `pipeline_info/`. Update a cached copy with `nextflow pull adamrtalbot/smfishquant`.

### `-profile`

Choose configuration profiles, comma-separated, for example `-profile test,docker`. Later profiles override earlier ones.

- Software: `docker`, `singularity`, `podman`, `shifter`, `charliecloud`, `apptainer`, `wave` (with one of the others), `conda`.
- Tests: `test`, `test_full`, `test_full_idr0047`.
- Institutional profiles from [nf-core/configs](https://github.com/nf-core/configs#documentation).

### `-resume`

Reuse the results of tasks whose inputs have not changed. Give a run name to resume a specific run: `-resume <run-name>`. List run names with `nextflow log`.

### `-c` and custom configuration

Add a config file with `-c` to change resources, executors or tool arguments. See the nf-core guides for [resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) and [tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments).

### Running in the background

The Nextflow process must run until the pipeline finishes. Use `-bg`, or run it inside `screen` or `tmux`. Limit the memory of the Nextflow Java process with `export NXF_OPTS='-Xms1g -Xmx4g'`.
