# adamrtalbot/smfishquant: Output

This page describes what the pipeline writes to `--outdir`. Paths are relative to that folder unless they say otherwise.

## What the pipeline writes

Per image, in `<image_id>/`:

- [Spot detection results](#spot-detection-results) for `spots` rows: spot table, label image, overlay and reader record.
- [Nuclei segmentation results](#nuclei-segmentation-results) for `nuclei` rows: feature table, label image and reader record.

Per run:

- [`samples.csv`](#samplescsv): the workflow output index, one row per analysed image with its result files.
- [Summary tables](#summary-tables): `summary/spot_summary.tsv` and `summary/nuclei_summary.tsv`.
- [Converted raw images and `samplesheet_zarr.csv`](#converted-raw-images-and-samplesheet_zarrcsv): raw copies, OME-Zarr conversions and a samplesheet for later runs.
- [MultiQC report](#multiqc-report) in `multiqc/`.
- [Provenance](#provenance): a Workflow Run RO-Crate and the files it refers to.
- [Pipeline information](#pipeline-information) in `pipeline_info/`.

The plane TIFF and the CLAHE image are intermediate files. They stay in the work directory.

## Example tree

A `nextflow run . -profile test,docker --outdir results` run writes this tree. The test samplesheet lists the same image twice, so the second image folder has the same files as the first.

```console
results/
├── fixture_4496763/
│   ├── fixture_4496763.io.json
│   ├── fixture_4496763.labels.ome.zarr/
│   ├── fixture_4496763.labels.tif
│   ├── fixture_4496763.overlay.png
│   └── fixture_4496763.spots.tsv
├── fixture_4496763_copy/
├── multiqc/
│   ├── multiqc_data/
│   ├── multiqc_plots/
│   └── multiqc_report.html
├── pipeline_info/
├── summary/
│   └── spot_summary.tsv
├── README.md
├── main.nf
├── nextflow.config
├── nextflow_schema.json
├── ro-crate-metadata.json
├── samples.csv
├── samplesheet_test.csv
└── samplesheet_zarr.csv
```

A run with nuclei rows also writes `<image_id>.features.tsv` in their folders and `summary/nuclei_summary.tsv`. A run with raw rows also writes `zarr/`, and `raw/` when it downloads files.

## Spot detection results

For each `spots` row, the pipeline reads one plane, applies CLAHE (contrast-limited adaptive histogram equalisation), detects spots with a Laplacian of Gaussian filter, draws a label image with one disk per spot and draws the spot contours over the CLAHE plane.

<details markdown="1">
<summary>Output files</summary>

- `<image_id>/`
  - `<image_id>.spots.tsv`: the spot table.
  - `<image_id>.labels.tif`: 16-bit label image. Spot _i_, in table order, is a disk with value _i_; the background is 0.
  - `<image_id>.labels.ome.zarr/`: the same label image as OME-Zarr (see [Label images](#label-images)).
  - `<image_id>.overlay.png`: the CLAHE plane with the spot contours in red.
  - `<image_id>.io.json`: the [reader record](#reader-record).

</details>

Spot table columns (tab-separated, one row per spot):

| Column      | Meaning                                           |
| ----------- | ------------------------------------------------- |
| `frame`     | Always 1: the pipeline analyses one plane.        |
| `pos_x`     | Spot centre, x in pixels.                         |
| `pos_y`     | Spot centre, y in pixels.                         |
| `scale`     | Gaussian scale of the filter that found the spot. |
| `radius`    | Spot radius in pixels.                            |
| `intensity` | Mean of the CLAHE plane inside the spot.          |

A plane without spots gives a spot table with one empty line and no header, as the Galaxy tool writes it. That image gets no label image and no overlay.

## Nuclei segmentation results

For each `nuclei` row, the pipeline reads one plane, applies CLAHE and a Gaussian filter, thresholds with Otsu's method, labels the connected objects and measures each one.

<details markdown="1">
<summary>Output files</summary>

- `<image_id>/`
  - `<image_id>.features.tsv`: the nuclei feature table.
  - `<image_id>.labels.tif`: label image. Nucleus _i_ has value _i_; the background is 0.
  - `<image_id>.labels.ome.zarr/`: the same label image as OME-Zarr (see [Label images](#label-images)).
  - `<image_id>.io.json`: the [reader record](#reader-record).

</details>

Nuclei feature table columns (tab-separated, one row per nucleus):

| Column              | Meaning                                                    |
| ------------------- | ---------------------------------------------------------- |
| `label`             | Value of the nucleus in the label image.                   |
| `mean_intensity`    | Mean of the CLAHE plane inside the nucleus.                |
| `area`              | Area in pixels.                                            |
| `perimeter`         | Perimeter in pixels.                                       |
| `major_axis_length` | Length of the major axis of the fitted ellipse, in pixels. |

An image without nuclei gives a header and no rows.

## Label images

The label image has the shape of the plane. The OME-Zarr copy is a standalone OME-Zarr 0.4 image with axes `y` and `x` and one level, `0`.

It is not written into the source image's `labels/` group, because the source is usually remote and read-only. Its `.zattrs` holds:

- `multiscales`: the source's pixel size, or `[1.0, 1.0]` when the source has none.
- `image-label`: marks it as a label image.
- `smfishquant:source`: a link to the source, with `url` (the source OME-Zarr), `image_id`, `channel` (the requested channel) and `z` (the z-plane, or `max`).

## Reader record

`<image_id>.io.json` records what the plane reader did, for both analyses. It holds:

- the source location, Zarr and OME-Zarr version, and level path;
- the requested and matched channel label and index, for example `TMR` and `5-TMR`;
- the time point `t` (empty for an image without a `t` axis), the z-plane `z` and the projection;
- the source shape, chunks (and shards for sharded arrays), data type and pixel sizes;
- every key fetched with its byte count, and `bytes_read`, the total bytes fetched.

Use `bytes_read` to see how much of the image a run read.

## samples.csv

`samples.csv` is the workflow output index: one row per analysed image, with a header. Rows are in the order the images finished.

| Column                                          | Meaning                                                                                                                                                                              |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `image_id`, `dataset`, `timepoint`, `replicate` | From the samplesheet; empty when not given.                                                                                                                                          |
| `analysis`                                      | `spots` or `nuclei`.                                                                                                                                                                 |
| `zarr`                                          | The OME-Zarr that was read. A `zarr` row keeps its location, with relative paths made absolute. A converted raw row gives its published copy, `<outdir>/zarr/<image_id>.ome.zarr/0`. |
| `io`                                            | The reader record, `<image_id>.io.json`.                                                                                                                                             |
| `spots`                                         | The spot table. Empty for nuclei rows.                                                                                                                                               |
| `labels_tif`, `labels_zarr`                     | The label image as TIFF and as OME-Zarr. Empty for a spot image without spots.                                                                                                       |
| `overlay`                                       | The overlay PNG. Empty for nuclei rows and for a spot image without spots.                                                                                                           |
| `features`                                      | The nuclei feature table. Empty for spot rows.                                                                                                                                       |

The first lines of `samples.csv` from the test run above, with `--outdir /data/results`:

```csv title="samples.csv"
"image_id","dataset","timepoint","replicate","analysis","zarr","io","spots","labels_tif","labels_zarr","overlay","features"
"fixture_4496763","idr0047","0min","1","spots","/data/smfishquant/tests/data/fixture.ome.zarr","/data/results/fixture_4496763/fixture_4496763.io.json","/data/results/fixture_4496763/fixture_4496763.spots.tsv","/data/results/fixture_4496763/fixture_4496763.labels.tif","/data/results/fixture_4496763/fixture_4496763.labels.ome.zarr","/data/results/fixture_4496763/fixture_4496763.overlay.png",""
```

The file columns hold absolute published paths, as Nextflow writes them; on an `s3://` outdir they are `s3://` URIs. So the file is tied to where the outdir lives: after you move or copy the outdir, the paths still point at the old place. Nextflow 26.04 quotes every value; later versions quote only values that need it. CSV readers accept both.

`samples.csv` is not valid `--input`, because the samplesheet schema rejects its result columns. Use `samplesheet_zarr.csv` to analyse the same images again. A `--convert_only` run writes no `samples.csv`.

## Summary tables

<details markdown="1">
<summary>Output files</summary>

- `summary/`
  - `spot_summary.tsv`: one row per spot image, sorted by `image_id`. Written when the samplesheet has spot rows.
  - `nuclei_summary.tsv`: one row per nuclei image, sorted by `image_id`. Written when the samplesheet has nuclei rows.

</details>

Both tables start with `image_id`, `dataset`, `timepoint` and `replicate`, from the samplesheet.

`spot_summary.tsv` then has:

| Column                                                                                 | Meaning                                                                                             |
| -------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `channel`                                                                              | The `--channel` value.                                                                              |
| `z`                                                                                    | The z-plane, counted from 0, or `max` for the maximum projection.                                   |
| `spot_count`                                                                           | Number of spots.                                                                                    |
| `intensity_mean`, `intensity_median`, `intensity_sd`, `intensity_min`, `intensity_max` | Statistics of the spot table's `intensity` column. `intensity_sd` is the sample standard deviation. |

An image without spots has `spot_count` 0 and empty statistics. `intensity_sd` is also empty for an image with one spot.

`nuclei_summary.tsv` then has:

| Column                | Meaning                                              |
| --------------------- | ---------------------------------------------------- |
| `n_objects`           | Number of nuclei.                                    |
| `area_mean`           | Mean nucleus area in pixels.                         |
| `area_median`         | Median nucleus area in pixels.                       |
| `mean_intensity_mean` | Mean over nuclei of each nucleus's `mean_intensity`. |

## Converted raw images and samplesheet_zarr.csv

<details markdown="1">
<summary>Output files</summary>

- `raw/<dataset>/`: copies of the raw files the pipeline downloaded (`http(s)://` and `ftp://` rows). A row without a dataset uses `raw/<image_id>/`. Local and `s3://` raw files are not copied.
- `zarr/<image_id>.ome.zarr/`: one OME-Zarr 0.4 conversion per raw row, written by bioformats2raw. The image is in `0/`, with axes `t`, `c`, `z`, `y`, `x`. `OME/METADATA.ome.xml` holds the full OME-XML metadata.
- `samplesheet_zarr.csv`: written by every run, one row per image of the samplesheet.

</details>

`samplesheet_zarr.csv` has the columns `image_id`, `zarr`, `dataset`, `timepoint`, `replicate` and `analysis`. `zarr` rows keep their location, with relative paths made absolute. Converted raw rows point at `<outdir>/zarr/<image_id>.ome.zarr/0`. Pass it as `--input` to analyse every image again without converting.

The analysis of a run reads each conversion from the work directory, not from `zarr/`. The published copy is for later runs.

The file is not called `samplesheet.csv` because the provenance files include a copy of the `--input` samplesheet under its own name, which could be `samplesheet.csv`.

## MultiQC report

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML report.
  - `multiqc_data/`: the data behind the report.
  - `multiqc_plots/`: static images of the report's tables and plots.

</details>

[MultiQC](https://multiqc.info) shows the spot summary and the nuclei summary as tables, one row per image, and lists the software versions of every tool. A `--convert_only` run writes no report.

## Provenance

<details markdown="1">
<summary>Output files</summary>

- `ro-crate-metadata.json`: a [Workflow Run RO-Crate](https://www.researchobject.org/workflow-run-crate/) of the run, written by the [nf-prov](https://github.com/nextflow-io/nf-prov) plugin.
- `README.md`, `main.nf`, `nextflow.config`, `nextflow_schema.json` and a copy of the `--input` samplesheet under its own name (`samplesheet_test.csv` in the example tree): files the crate refers to.

</details>

The crate records the run's parameters, the workflow, one step per task and the published files. OME-Zarr images are read where they are, so they are not files in the crate. Their locations are in the samplesheet copy and in each `<image_id>.io.json`.

## Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - `execution_report_<timestamp>.html`, `execution_timeline_<timestamp>.html`, `execution_trace_<timestamp>.txt` and `pipeline_dag_<timestamp>.html`: Nextflow's reports of the run.
  - `nf_core_smfishquant_software_mqc_versions.yml`: the version of every tool used.
  - `params_<timestamp>.json`: the parameters of the run.
  - `pipeline_report.html` and `pipeline_report.txt`: written only when you set `--email` or `--email_on_fail`.

</details>

Use these reports to find failed tasks and to see run times and resource use.
