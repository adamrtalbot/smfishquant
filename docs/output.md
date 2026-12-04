# nf-core/smfishquant: Output

## Introduction

This document describes the output produced by the pipeline. Most of the plots are taken from the MultiQC report, which summarises results at the end of the pipeline.

The directories listed below will be created in the results directory after the pipeline has finished. All paths are relative to the top-level results directory.

<!-- TODO nf-core: Write this documentation describing your workflow's output -->

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/). For each samplesheet row it runs `subworkflows/local/detect_spots`:

1. `OMEZARR_READPLANE`: read the selected channel and z-plane (or the maximum projection over z) from level 0 of the OME-Zarr, fetching only the metadata keys and the plane's chunks.
2. `GALAXY_HISTOGRAMEQUALIZATION`: CLAHE (Galaxy `2d_histogram_equalization` 0.18.1+galaxy0).
3. `GALAXY_SPOTDETECTION2D`: LoG spot detection on the CLAHE plane (Galaxy `spot_detection_2d` 0.1+galaxy0), settings from `--spot_*`.
4. `GALAXY_POINTS2LABELIMAGE`: label image from the spot table (Galaxy `points2labelimage` 0.4+galaxy0), as TIFF and OME-Zarr.
5. `GALAXY_OVERLAYIMAGES`: red spot contours on the CLAHE plane (Galaxy `overlay_images` 0.0.4+galaxy4).

Then:

- [Spot summary](#spot-summary) - one table row per image, also shown in MultiQC
- [Per-image results](#per-image-results) - spot table, label image, overlay and reader I/O record, in one folder per image
- [Converted raw rows and the written samplesheet](#converted-raw-rows-and-the-written-samplesheet) - Raw image copy, OME-Zarr conversion and `samplesheet_zarr.csv`
- [MultiQC](#multiqc) - Aggregate report describing results and QC from the whole pipeline
- [Provenance](#provenance) - Workflow Run RO-Crate of the run
- [Pipeline information](#pipeline-information) - Report metrics generated during the workflow execution

### Per-image results

<details markdown="1">
<summary>Output files</summary>

- `<image_id>/`
  - `<image_id>.spots.tsv`: spot table with columns `frame`, `pos_x`, `pos_y`, `scale`, `radius`, `intensity` (`intensity` is the mean of the CLAHE plane in the spot). A plane without spots gives a file with a single empty line and no header, as Galaxy writes it.
  - `<image_id>.labels.tif`: uint16 label image; spot _i_ (row order) is a disk of label _i_. Absent when no spot was found.
  - `<image_id>.labels.ome.zarr/`: the same label image as OME-Zarr, see [below](#label-image-and-its-link-to-the-source-image). Absent when no spot was found.
  - `<image_id>.overlay.png`: CLAHE plane with the spot contours in red (thickness 2). Absent when no spot was found.
  - `<image_id>.io.json`: what the plane reader did: requested and matched channel label, z or projection, source shape and chunks, pixel sizes, every key fetched with its size, the chunk keys and the bytes read.

</details>

The image folder is named after the samplesheet `image_id`. These files are published through the workflow `output` block in `main.nf`. The raw and CLAHE planes are intermediate and stay in the work directory. On the test fixture (TMR, z=10, tutorial values) the spot table, label TIFF and overlay PNG are byte-identical to the outputs of the Galaxy tools' own scripts in `tests/data/expected/`.

### Spot summary

<details markdown="1">
<summary>Output files</summary>

- `summary/`
  - `spot_summary.tsv`: one row per image, sorted by image ID.

</details>

Columns: `image_id`, `dataset`, `timepoint`, `replicate` (from the samplesheet; empty when not given), `channel`, `z` (0-based z index or `max`), `spot_count`, and `intensity_mean`, `intensity_median`, `intensity_sd`, `intensity_min`, `intensity_max`. The intensity is the `intensity` column of the Galaxy spot table (the mean of the CLAHE image in the spot). `intensity_sd` is the sample standard deviation (n-1), empty for fewer than two spots. An image without spots has `spot_count` 0 and empty statistics. `SPOTSUMMARY` writes the same table in MultiQC custom-content format, which `multiqc/multiqc_report.html` shows as the "Spot summary" section.

### Label image and its link to the source image

`GALAXY_POINTS2LABELIMAGE` turns a spot table into a label image identical to Galaxy `points2labelimage` 0.4+galaxy0 (header row, no XY swap, not binary; spot _i_ is a disk of label _i_ with the spot's radius). It takes the image shape from the input plane (2048 × 2048 on idr0047). The label image is written twice:

- `<id>.labels.tif`: uint16 TIFF.
- `<id>.labels.ome.zarr`: a standalone [OME-Zarr](https://ngff.openmicroscopy.org/0.4/) (NGFF 0.4) image with axes `y`, `x`, one level-0 array (`0`, uint16, one uncompressed chunk) equal to the TIFF.

The label is a standalone image, not a group under the source's `labels/`. The source is public and read-only, and a 2D label cannot sit in the `labels/` group of the 4D (`c`, `z`, `y`, `x`) image, which requires matching dimensions. Instead, `.zattrs` holds:

- `multiscales`: version 0.4, axes `y`, `x`, one scale transformation. The scale is the source's physical pixel size when the source has one and `[1.0, 1.0]` otherwise (idr0047 images have no x/y pixel size).
- `image-label`: `{"version": "0.4"}`, which marks the image as a label image. Its optional `source.image` link is not set, because it is a relative path inside the same zarr hierarchy and the source is remote.
- `smfishquant:source`: custom block that links the label to its source: `url` (source OME-Zarr), `image_id` (the samplesheet `image_id`), `channel` (the `--channel` value, e.g. `TMR`; the matched label, e.g. `5-TMR`, is in `<image_id>.io.json`) and `z` (0-based z index, or `max` for the maximum projection).

The module validates its own output on every run: after writing, the script reads the OME-Zarr back with `ome-zarr` 0.9.0 (`ome_zarr.reader.Reader`) and fails unless the node has the `Label` and `Multiscales` specs and level 0 has the input plane's shape. The module's nf-test additionally checks that level 0 equals the Galaxy label TIFF pixel for pixel, the `smfishquant:source` block, the scale transformation (a source pixel size of `0.1,0.1` in the meta gives `[0.1, 0.1]`) and the versions of the tool, `zarr` and `ome-zarr`, which the script reads from the container at runtime. The `z: max` value is passed through as text like any other `z` and is not tested separately.

### Converted raw rows and the written samplesheet

<details markdown="1">
<summary>Output files</summary>

- `raw/<dataset>/`: the raw files of `raw` rows with an `http(s)://` or `ftp://` location, copied by the run (`raw/<image_id>/` for a row without a dataset). Not written for local or `s3://` raw files, which are used in place.
- `zarr/<image_id>.ome.zarr/`: one OME-Zarr per `raw` row, written by bioformats2raw. The image is in `0/` (NGFF 0.4, axes `t, c, z, y, x`, channel names and physical sizes in `0/.zattrs`); `OME/METADATA.ome.xml` holds the full OME-XML.
- `samplesheet_zarr.csv`: always written. One row per image, columns `image_id,zarr,dataset,timepoint,replicate`: `zarr` rows at their resolved location, converted rows at `<outdir>/zarr/<image_id>.ome.zarr/0`. It is checked against `assets/schema_input.json` at the end of the run and is valid as `--input` of a later run, which analyses every image without converting again.

</details>

The file is called `samplesheet_zarr.csv`, not `samplesheet.csv`, because the nf-prov plugin copies the `--input` file into the outdir under its own name, so a file written as `samplesheet.csv` would be overwritten by an input of that name. With `--convert_only` the run stops after these files: there are no per-image results, summary or MultiQC report.

### MultiQC

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML file that can be viewed in your web browser.
  - `multiqc_data/`: directory containing parsed statistics from the different tools used in the pipeline.
  - `multiqc_plots/`: directory containing static images from the report in various formats.

</details>

[MultiQC](http://multiqc.info) is a visualization tool that generates a single HTML report summarising all samples in your project. Most of the pipeline QC results are visualised in the report and further statistics are available in the report data directory.

Results generated by MultiQC collate pipeline QC from supported tools e.g. FastQC. The pipeline has special steps which also allow the software versions to be reported in the MultiQC output for future traceability. For more information about how to use MultiQC reports, see <http://multiqc.info>.

### Provenance

<details markdown="1">
<summary>Output files</summary>

- `ro-crate-metadata.json`
  - [Workflow Run RO-Crate](https://www.researchobject.org/workflow-run-crate/) of the run, written by the [nf-prov](https://github.com/nextflow-io/nf-prov) plugin (`wrroc` format, pinned in `nextflow.config`).

</details>

The crate records the run's parameters, the workflow, one step per task and the published outputs. `OMEZARR_READPLANE` takes the zarr location as a value, so no task stages the zarr and nf-prov cannot list it as an input file. The zarr locations are in the crate three ways:

1. The samplesheet given by `--input` is a `File` entity (for example `samplesheet_test.csv`), and it lists every zarr URL.
2. The `input` parameter appears among the run parameters (`PropertyValue` entities of the run's `CreateAction`).
3. Each published `<id>/<id>.io.json` is a `File` entity, and its content names the source zarr URL.

The crate passes all 57 checks of `rocrate-validator validate -p workflow-run-crate-0.5 <outdir>` (roc-validator 0.14.0). The software versions file is published through the workflow `output` block, not `storeDir`, so that nf-prov lists it relative to the crate root. The newer 0.6 profile is not checked, because nf-prov 1.7.0 does not target it. nf-prov 1.8.0 needs Nextflow 26.10.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - Reports generated by Nextflow: `execution_report.html`, `execution_timeline.html`, `execution_trace.txt` and `pipeline_dag.dot`/`pipeline_dag.svg`.
  - Reports generated by the pipeline: `pipeline_report.html`, `pipeline_report.txt` and `software_versions.yml`. The `pipeline_report*` files will only be present if the `--email` / `--email_on_fail` parameter's are used when running the pipeline.
  - Reformatted samplesheet files used as input to the pipeline: `samplesheet.valid.csv`.
  - Parameters used by the pipeline run: `params.json`.

</details>

[Nextflow](https://docs.seqera.io/platform-cloud/reports/overview) provides excellent functionality for generating various reports relevant to the running and execution of the pipeline. This will allow you to troubleshoot errors with the running of the pipeline, and also provide you with other information such as launch commands, run times and resource usage.
