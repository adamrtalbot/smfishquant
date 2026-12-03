# nf-core/smfishquant: Output

## Introduction

This document describes the output produced by the pipeline. Most of the plots are taken from the MultiQC report, which summarises results at the end of the pipeline.

The directories listed below will be created in the results directory after the pipeline has finished. All paths are relative to the top-level results directory.

<!-- TODO nf-core: Write this documentation describing your workflow's output -->

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/) and processes data using the following steps:

- [FastQC](#fastqc) - Raw read QC
- [Ingest mode](#ingest-mode) - Raw image copy, OME-Zarr conversion and samplesheet (`--mode ingest`)
- [MultiQC](#multiqc) - Aggregate report describing results and QC from the whole pipeline
- [Pipeline information](#pipeline-information) - Report metrics generated during the workflow execution

### FastQC

<details markdown="1">
<summary>Output files</summary>

- `fastqc/`
  - `*_fastqc.html`: FastQC report containing quality metrics.
  - `*_fastqc.zip`: Zip archive containing the FastQC report, tab-delimited data file and plot images.

</details>

[FastQC](http://www.bioinformatics.babraham.ac.uk/projects/fastqc/) gives general quality metrics about your sequenced reads. It provides information about the quality score distribution across your reads, per base sequence content (%A/T/G/C), adapter contamination and overrepresented sequences. For further reading and documentation see the [FastQC help pages](http://www.bioinformatics.babraham.ac.uk/projects/fastqc/Help/).

### Ingest mode

<details markdown="1">
<summary>Output files</summary>

- `raw/<dataset>/`: the raw files copied from a remote `--ingest_source` (not written when the source is a local path or `s3://`).
- `zarr/<image_id>.ome.zarr/`: one OME-Zarr per image, written by bioformats2raw. The image is in `0/` (NGFF 0.4, axes `t, c, z, y, x`, channel names and physical sizes in `0/.zattrs`); `OME/METADATA.ome.xml` holds the full OME-XML.
- `samplesheet.csv`: one row per converted image, columns `image_id,zarr,dataset,timepoint,replicate`, with `zarr` = `<outdir>/zarr/<image_id>.ome.zarr/0`. It is checked against `assets/schema_input.json` at the end of the run and can be passed to the analysis mode as `--input`.
- `pipeline_info/nf_core_smfishquant_ingest_software_versions.yml`: versions of aria2 and bioformats2raw.

</details>

### Label image and its link to the source image

`GALAXY_POINTS2LABELIMAGE` turns a spot table into a label image identical to Galaxy `points2labelimage` 0.4+galaxy0 (header row, no XY swap, not binary; spot _i_ is a disk of label _i_ with the spot's radius). It takes the image shape from the input plane (2048 × 2048 on idr0047). The label image is written twice:

- `<id>.labels.tif`: uint16 TIFF.
- `<id>.labels.ome.zarr`: a standalone [OME-Zarr](https://ngff.openmicroscopy.org/0.4/) (NGFF 0.4) image with axes `y`, `x`, one level-0 array (`0`, uint16, one uncompressed chunk) equal to the TIFF.

The label is a standalone image, not a group under the source's `labels/`. The source is public and read-only, and a 2D label cannot sit in the `labels/` group of the 4D (`c`, `z`, `y`, `x`) image, which requires matching dimensions. Instead, `.zattrs` holds:

- `multiscales`: version 0.4, axes `y`, `x`, one scale transformation. The scale is the source's physical pixel size when the source has one and `[1.0, 1.0]` otherwise (idr0047 images have no x/y pixel size).
- `image-label`: `{"version": "0.4"}`, which marks the image as a label image. Its optional `source.image` link is not set, because it is a relative path inside the same zarr hierarchy and the source is remote.
- `smfishquant:source`: custom block that links the label to its source: `url` (source OME-Zarr), `image_id` (IDR image ID), `channel` (channel label, e.g. `5-TMR`) and `z` (0-based z index, or `max` for the maximum projection).

The module validates its own output on every run: after writing, the script reads the OME-Zarr back with `ome-zarr` 0.9.0 (`ome_zarr.reader.Reader`) and fails unless the node has the `Label` and `Multiscales` specs and level 0 has the input plane's shape. The module's nf-test additionally checks that level 0 equals the Galaxy label TIFF pixel for pixel, the `smfishquant:source` block, the scale transformation (a source pixel size of `0.1,0.1` in the meta gives `[0.1, 0.1]`) and the versions of the tool, `zarr` and `ome-zarr`, which the script reads from the container at runtime. The `z: max` value is passed through as text like any other `z` and is not tested separately.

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
