# adamrtalbot/smfishquant: Output

## Introduction

This page describes what the pipeline writes to `--outdir`. All paths are relative to that folder.

A `-profile test,docker` run (spot rows only) writes this tree (two images, `fixture_4496763` and `fixture_4496763_copy`; the second folder is the same as the first):

```console
results/
├── fixture_4496763/
│   └── TMR_z10_t0/
│       ├── fixture_4496763_TMR_z10_t0.io.json
│       ├── fixture_4496763_TMR_z10_t0.labels.ome.zarr/
│       ├── fixture_4496763_TMR_z10_t0.labels.tif
│       ├── fixture_4496763_TMR_z10_t0.overlay.png
│       └── fixture_4496763_TMR_z10_t0.spots.tsv
├── fixture_4496763_copy/
├── multiqc/
│   ├── multiqc_data/
│   ├── multiqc_plots/
│   └── multiqc_report.html
├── pipeline_info/
│   ├── execution_report_<timestamp>.html
│   ├── execution_timeline_<timestamp>.html
│   ├── execution_trace_<timestamp>.txt
│   ├── nf_core_smfishquant_software_mqc_versions.yml
│   ├── params_<timestamp>.json
│   └── pipeline_dag_<timestamp>.html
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

A run with `raw` rows also writes `raw/` and `zarr/`.

## Pipeline overview

For each plane of each spot image (`analysis` `spots`, the default), the pipeline:

1. Reads the plane (a `--channel` at a `--z` and `--t`, or the maximum projection over z) from level 0 of the OME-Zarr. It fetches only the metadata and that plane's chunks.
2. Applies CLAHE (contrast-limited adaptive histogram equalisation) to the plane.
3. Detects spots with a Laplacian of Gaussian (LoG) filter, using the `--spot_*` settings.
4. Draws a label image with one disk per spot.
5. Draws the spot contours in red over the CLAHE plane.

The plane TIFF and the CLAHE image are intermediate files. They stay in the work directory and are not published.

For each plane of each nuclei image (`analysis` `nuclei`), the pipeline reads the plane, applies CLAHE and a Gaussian filter, thresholds with Otsu's method, labels the connected objects and measures each one. See [Nuclei results](#nuclei-results).

Then, for the whole run, the pipeline writes:

- [Per-image results](#per-image-results): spot table, label image, overlay and reader record, one folder per image.
- [Sample index](#sample-index): `samples.csv`, one row per analysed plane with its metadata, its OME-Zarr and its result files.
- [Nuclei results](#nuclei-results): label image, feature table and `summary/nuclei_summary.tsv` for nuclei rows.
- [Spot summary](#spot-summary): one row per spot plane, also shown in MultiQC.
- [Converted raw rows and the written samplesheet](#converted-raw-rows-and-the-written-samplesheet): raw copies, OME-Zarr conversions and `samplesheet_zarr.csv`.
- [MultiQC](#multiqc): a report of the whole run.
- [Provenance](#provenance): a Workflow Run RO-Crate of the run.
- [Pipeline information](#pipeline-information): Nextflow reports and software versions.

### Per-image results

<details markdown="1">
<summary>Output files</summary>

- `<image_id>/<plane>/`
  - `<image_id>_<plane>.spots.tsv`: spot table with columns `frame`, `pos_x`, `pos_y`, `scale`, `radius` and `intensity`. `intensity` is the mean of the CLAHE plane in the spot. A plane without spots gives a file with one empty line and no header, as Galaxy writes it.
  - `<image_id>_<plane>.labels.tif`: 16-bit label image. Spot _i_ (in table order) is a disk with value _i_.
  - `<image_id>_<plane>.labels.ome.zarr/`: the same label image as OME-Zarr. See [below](#label-image-and-its-source).
  - `<image_id>_<plane>.overlay.png`: the CLAHE plane with the spot contours in red.
  - `<image_id>_<plane>.io.json`: what the plane reader did: the requested and matched channel label, the z index or projection, the source shape, chunks and pixel sizes, and every key it fetched with its size in bytes.

</details>

The first folder is named after the samplesheet `image_id`, the second after the plane: `<channel>_z<z>_t<t>`, or `<channel>_max_t<t>` for a maximum projection (for example `TMR_z10_t0`, `TMR_max_t3`). Characters in a channel label other than letters, digits, `.` and `-` become `_`. The pipeline writes the label image and overlay only for planes with at least one spot.

### Sample index

<details markdown="1">
<summary>Output files</summary>

- `samples.csv`: one row per analysed plane, with a header.

</details>

Columns:

- `image_id`, `dataset`, `timepoint`, `replicate`: from the samplesheet, empty when not given.
- `plane`: the plane name, as in the folder.
- `channel`, `z`, `t`, `projection`: the plane. `z` is the 0-based index, empty for a maximum projection. `projection` is `none` or `max`.
- `analysis`: `spots` or `nuclei`.
- `zarr`: the OME-Zarr the plane was read from. A `zarr` row keeps its location as the pipeline resolved it (relative paths become absolute). A converted `raw` row lists its published copy, `<outdir>/zarr/<image_id>.ome.zarr/0`, as `samplesheet_zarr.csv` does.
- `io`, `spots`, `labels_tif`, `labels_zarr`, `overlay`: the plane's `<image_id>_<plane>.io.json`, `.spots.tsv`, `.labels.tif`, `.labels.ome.zarr` and `.overlay.png`. `labels_tif`, `labels_zarr` and `overlay` are empty for a plane without spots. A nuclei row has an empty `spots` and `overlay`.
- `features`: the plane's `<image_id>_<plane>.features.tsv`. Empty for spot rows.

Example row of a `-profile test` run with `--outdir /data/results`:

```csv title="samples.csv"
image_id,plane,channel,z,t,projection,analysis,dataset,timepoint,replicate,zarr,io,spots,labels_tif,labels_zarr,overlay,features
fixture_4496763,TMR_z10_t0,TMR,10,0,none,spots,idr0047,0min,1,/data/smfishquant/tests/data/fixture.ome.zarr,/data/results/fixture_4496763/TMR_z10_t0/fixture_4496763_TMR_z10_t0.io.json,/data/results/fixture_4496763/TMR_z10_t0/fixture_4496763_TMR_z10_t0.spots.tsv,/data/results/fixture_4496763/TMR_z10_t0/fixture_4496763_TMR_z10_t0.labels.tif,/data/results/fixture_4496763/TMR_z10_t0/fixture_4496763_TMR_z10_t0.labels.ome.zarr,/data/results/fixture_4496763/TMR_z10_t0/fixture_4496763_TMR_z10_t0.overlay.png,
```

The file paths are absolute: Nextflow writes the published location of each file, an `s3://` URI when `--outdir` is on S3. The file is therefore tied to where the outdir lives. If you move or copy the outdir, the paths still point at the old location. Rows are in the order the planes finished, not sorted. Nextflow 26.04 puts double quotes around every value, and later versions only around values that need them; CSV readers accept both.

Read it from the shell or from Python:

```bash
cut -d, -f1,2,13 results/samples.csv | tr -d '"'   # image_id, plane and spot table of each plane
```

```python
import pandas as pd; samples = pd.read_csv("results/samples.csv").sort_values(["image_id", "plane"])
```

`samples.csv` is not valid `--input`: the samplesheet schema rejects its result columns. To analyse the same images again, use `samplesheet_zarr.csv`.

With `--convert_only`, no image is analysed and the pipeline writes no `samples.csv`. `samplesheet_zarr.csv` lists the converted OME-Zarr.

### Spot summary

<details markdown="1">
<summary>Output files</summary>

- `summary/`
  - `spot_summary.tsv`: one row per plane, sorted by image ID, then plane.

</details>

Columns:

- `image_id`, `dataset`, `timepoint`, `replicate`: from the samplesheet, empty when not given.
- `plane`, `channel`, `z`, `t`, `projection`: the plane analysed. `z` is the 0-based index, or `max` for the maximum projection.
- `spot_count`: the number of spots.
- `intensity_mean`, `intensity_median`, `intensity_sd`, `intensity_min`, `intensity_max`: statistics of the spot table's `intensity` column. `intensity_sd` is the sample standard deviation and is empty for fewer than two spots.

A plane without spots has `spot_count` 0 and empty statistics. The MultiQC report shows the same table as its "Spot summary" section.

### Label image and its source

The label image has the plane's shape (2048 × 2048 for idr0047). The OME-Zarr copy is a standalone NGFF 0.4 image with axes `y` and `x` and one level, `0`, equal to the TIFF.

It is not stored in the source image's `labels/` group, because the source is usually read-only and remote. Instead, its `.zattrs` holds:

- `multiscales`: the source's pixel size as the scale, or `[1.0, 1.0]` when the source has none (idr0047 has none).
- `image-label`: marks the image as a label image.
- `smfishquant:source`: links the label to its source, with `url` (the source OME-Zarr), `image_id`, `channel` (the requested channel) and `z` (the z index or `max`). The matched channel label, for example `5-TMR`, is in `<image_id>_<plane>.io.json`.

### Nuclei results

<details markdown="1">
<summary>Output files</summary>

- `<image_id>/<plane>/`
  - `<image_id>_<plane>.labels.tif`: label image. Nucleus _i_ has value _i_; the background is 0.
  - `<image_id>_<plane>.labels.ome.zarr/`: the same label image as OME-Zarr, with the `smfishquant:source` link described [above](#label-image-and-its-source).
  - `<image_id>_<plane>.features.tsv`: one row per nucleus with columns `label`, `mean_intensity`, `area`, `perimeter` and `major_axis_length`. Area, perimeter and axis length are in pixels; `mean_intensity` is the mean of the CLAHE plane in the nucleus. A plane without nuclei gives a header and no rows.
  - `<image_id>_<plane>.io.json`: what the plane reader did, as for spot rows.
- `summary/nuclei_summary.tsv`: one row per nuclei plane, sorted by image ID, then plane, with columns `image_id`, `plane`, `channel`, `z`, `t`, `projection`, `dataset`, `timepoint`, `replicate`, `n_objects`, `area_mean`, `area_median` and `mean_intensity_mean` (the mean over nuclei of each nucleus's mean intensity).

</details>

The MultiQC report shows `nuclei_summary.tsv` as its "Nuclei summary" section. The pipeline writes `nuclei_summary.tsv` only when the samplesheet has nuclei rows, and `spot_summary.tsv` only when it has spot rows.

### Converted raw rows and the written samplesheet

<details markdown="1">
<summary>Output files</summary>

- `raw/<dataset>/`: copies of raw files that the pipeline downloaded (`http(s)://` and `ftp://` rows). A row without a dataset uses `raw/<image_id>/`. Local and `s3://` raw files are not copied.
- `zarr/<image_id>.ome.zarr/`: one OME-Zarr per `raw` row, written by bioformats2raw. The image is in `0/` (NGFF 0.4, axes `t`, `c`, `z`, `y`, `x`). `OME/METADATA.ome.xml` holds the full OME-XML.
- `samplesheet_zarr.csv`: written by every run. One row per image, with columns `image_id,zarr,dataset,timepoint,replicate,analysis,channel,z,t,projection,nuclei_channel,nuclei_z`. The plane cells hold the row's effective plane lists with `;` between items: spot rows fill `channel`, `z`, `t` and `projection`, nuclei rows `nuclei_channel` and `nuclei_z`. Used as `--input` with no plane flags, the file reproduces the same planes.

</details>

The spot detection of the same run reads the conversion from the work directory. The published `zarr/` folder and `samplesheet_zarr.csv` are for later runs. In `samplesheet_zarr.csv`, `zarr` rows keep their resolved location and converted rows point at `<outdir>/zarr/<image_id>.ome.zarr/0`. Pass it as `--input` to analyse every image again without converting.

The file is called `samplesheet_zarr.csv`, not `samplesheet.csv`, because the provenance plugin copies the `--input` file into the outdir under its own name (`samplesheet_test.csv` in the tree above).

With `--convert_only`, the run writes only these files, `pipeline_info/` and the provenance files: no per-image results, `samples.csv`, summary or MultiQC report.

### MultiQC

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML report that you can open in a web browser.
  - `multiqc_data/`: the parsed data behind the report.
  - `multiqc_plots/`: static images of the report's plots.

</details>

[MultiQC](https://multiqc.info) collects the spot and nuclei summaries and the software versions of every tool in one report.

### Provenance

<details markdown="1">
<summary>Output files</summary>

- `ro-crate-metadata.json`: a [Workflow Run RO-Crate](https://www.researchobject.org/workflow-run-crate/) of the run, written by the [nf-prov](https://github.com/nextflow-io/nf-prov) plugin.
- `README.md`, `main.nf`, `nextflow.config`, `nextflow_schema.json` and the `--input` samplesheet: copies that the crate refers to.

</details>

The crate records the run's parameters, the workflow, one step per task and the published outputs. The pipeline reads OME-Zarr images in place, so they are not files in the crate. Their locations are in the `--input` samplesheet copy, in the `input` parameter and in each published `<image_id>_<plane>.io.json`.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - Nextflow reports: `execution_report_<timestamp>.html`, `execution_timeline_<timestamp>.html`, `execution_trace_<timestamp>.txt` and `pipeline_dag_<timestamp>.html`.
  - `nf_core_smfishquant_software_mqc_versions.yml`: the version of every tool used.
  - `params_<timestamp>.json`: the parameters of the run.
  - `pipeline_report.html` and `pipeline_report.txt`: only written when you set `--email` or `--email_on_fail`.

</details>

Use these reports to troubleshoot failed tasks and to see run times and resource usage.
