# smfishquant: requirements

A Nextflow pipeline that detects and counts single-molecule RNA FISH (smFISH) spots in microscopy images read directly from OME-Zarr in object storage. It reproduces the Galaxy Training Network (GTN) workflow "2D spot detection" (Massei, GTN:T00498) and runs it on a full public study, not just one image.

This is a pilot for the BioFAIR Methods Commons bioimaging use case (EUC1). The partners use Galaxy, which needs streamed OME-Zarr to be written out as TIFF and uploaded before it can analyse it. The pilot shows how practical the alternative is: a Nextflow pipeline that reads only the chunks it needs from OME-Zarr, writes results back to object storage, and records provenance as a Workflow Run RO-Crate.

Nothing exists yet: no code, no test data, no expected outputs. Build everything, including the data ingest.

## Reference analysis

The GTN workflow `2025_2D_spot_detection` (MIT). Workflow file: <https://github.com/galaxyproject/training-material/blob/main/topics/imaging/tutorials/2D-spot-detection/workflows/2025_2D_spot_detection.ga>. Tutorial: <https://training.galaxyproject.org/training-material/topics/imaging/tutorials/2D-spot-detection/tutorial.html>.

| # | Step | Galaxy tool (source in <https://github.com/BMCV/galaxy-image-analysis/tree/master/tools>) | Parameters in the workflow file |
|---|---|---|---|
| 1 | Fetch one channel and one z-plane of an IDR image as TIFF | `idr_download_by_ids` 0.45 | channel `5-TMR`, z = 10, frame 0 |
| 2 | Contrast normalisation | `2d_histogram_equalization` 0.18.1+galaxy0 | CLAHE |
| 3 | Spot detection | `spot_detection_2d` 0.1+galaxy0 | LoG filter, scale 1–2, absolute threshold 0.05, relative threshold 0, boundary 5 |
| 4 | Spot coordinates to label image | `points2labelimage` 0.4+galaxy0 | 2048 × 2048, header row, no XY swap, not binary |
| 5 | Overlay of label contours on the normalised image | `overlay_images` 0.0.4+galaxy4 | contours, thickness 2, red |

The tutorial text uses different spot-detection values than the workflow file: absolute threshold 0.25 and boundary 10, which it says gives 1649 spots on IDR image 4496770 (TMR, z = 10). Support both as parameter values. Default to the workflow file's values unless the user answers otherwise.

Step 1 is replaced by reading OME-Zarr. Steps 2–5 must give the same results as the Galaxy tools for the same input plane and parameters.

## Data: IDR study idr0047

Li et al. (2019), smFISH of STL1 and CTT1 mRNA in *S. cerevisiae* under NaCl stress. IDR project idr0047-neuert-yeastmRNA.

- 337 images in 5 datasets (Exp1_rep1, Exp1_rep2, Exp2_rep1, Exp2_rep2, Exp2_rep3). Each raw image is 2048 × 2048, 25 z-planes 200 nm apart, uint16, with channels including TRANS, DAPI, TMR (STL1 probes) and CY5 (CTT1 probes).
- Raw TIFF files are on <https://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/>. Folder names start with `#` (for example `#1_Raw_Images`), which must be written as `%23` in URLs.
- The OME companion files that define each image (which TIFF files and planes form it) are in <https://github.com/IDR/idr0047-neuert-yeastmRNA/tree/master/companions>. The file paths and annotations are in `experimentA/` in the same repository.
- The authors' own analysis outputs (cell and nucleus masks, filtered spot images) are in each dataset's `#2_Analyzed_images` folder. Per-image mRNA counts are in the study's processed data.
- Only one image is published as OME-Zarr: `s3://idr/zarr/v0.4/idr0047A/4496763.zarr` (Exp1_rep1_0min_im1, 4 channels × 25 z-planes, about 712 MB). It is readable anonymously from the S3 endpoint `https://livingobjects.ebi.ac.uk` with path-style access. The endpoint `uk1s3.embassy.ebi.ac.uk` has refused connections in testing.
- Estimated size of the raw study: 0.3–0.4 TB from the image dimensions. IDR's study file says 0.055 TB. Measure the real size during ingest and record it.

Check each of these facts before relying on it, and record what you find.

## Ingest

The pipeline repository must include the ingest, so that anyone can reproduce the dataset from the public source:

1. Copy the raw idr0047 files from EBI to S3 on Seqera Platform. Do not route data through the Factory host.
2. Convert each image to OME-Zarr (for example with `bioformats2raw` and the companion files), keeping channel names and physical sizes where the source has them.
3. Write a samplesheet of the converted images with their IDR image ID, dataset, time point and replicate.

Choose whether the ingest is a separate workflow in the same repository or a mode of the main pipeline, and say why. It must use the same conventions, containers and tests as the main pipeline.

> **Requirement update, 2026-12-04:** the ingest is no longer a mode. `--mode` and the `--ingest_*` parameters are removed. The samplesheet has `zarr` and `raw` columns, exactly one per row: zarr rows are analysed, raw rows are copied, converted to OME-Zarr and analysed, in the same run. `--convert_only` stops after converting and writing `<outdir>/samplesheet_zarr.csv`, which every run writes and a later run can read as `--input`. See `docs/usage.md`.

Store the ingested study under `s3://scidev-playground-permanent/smfishquant/idr0047/`. Write run work directories under `s3://scidev-playground-eu-west-2/smfishquant/work`.

## Pipeline

- Input: a samplesheet with one row per image. Each row gives an OME-Zarr location (`s3://` or `https://`), an image ID and metadata. It must work both on the ingested copy and directly on the public IDR OME-Zarr (`4496763.zarr`) from EBI's endpoint.
- Supported OME-Zarr locations: a local path or `https://` URL (Docker, Podman, Conda), `s3://` (public with `--zarr_anon`, or private, including AWS Batch), an HPC shared directory (Singularity or Apptainer) and a Kubernetes PVC. Azure (`az://`) and Google Cloud Storage (`gs://`) are not supported. See `docs/usage.md`.
- Plane selection by parameter: channel by name (default `TMR`), and z-plane (default 10, to match the tutorial). Also support a maximum projection over z as an option.
- Read only the selected chunks from OME-Zarr. Do not copy whole images into the task when one plane is needed. Show this, for example with bytes read or the task's I/O.
- Steps 2–5 of the reference analysis, per image.
- A table of per-image results: image ID, metadata, spot count and summary statistics of spot intensity. Plus a MultiQC report.
- Outputs: per-image spot table (TSV, same columns as the Galaxy tool), label image, and overlay PNG. Write the label image as a standalone OME-Zarr next to the outputs, and say how it links back to its source image.
- A Workflow Run RO-Crate for each run (nf-prov).

## Standards

- nf-core conventions and template layout: nf-schema parameter schema and samplesheet validation, `test` and `test_full` profiles, modules under `modules/` with `meta.yml`, nf-test for modules, subworkflows and the pipeline, linting with `nextflow lint` and nf-core tools where they apply. Use nf-core modules where their command and contract fit.
- Pin tool versions. Containers must be public, for example built through Seqera Containers or Wave from conda packages.
- Target Nextflow 26.04.

## Verification

- Expected outputs must come from an independent source: the Galaxy tools' own code at the pinned versions, run on the same input plane. Commit the script that makes them, and the small inputs it uses.
- Required check: on IDR image 4496770 (TMR, z = 10) with the tutorial's parameters, report the spot count next to the tutorial's 1649. Explain any difference with evidence.
- The `test` profile must run in CI in a few minutes on a small input.

## Full-size run on Seqera Platform

Prove the pipeline at scale, not only on test data:

- Workspace: `scidev/testing`, workspace ID `162690105070735`.
- Compute environment: an AWS Batch environment in `eu-west-2` with Fusion and Wave, allowed to read and write `s3://scidev-playground-permanent` and `s3://scidev-playground-eu-west-2`. The environments `kinnex-london-fusion` and `rnasplice-london-fusion` in the same workspace are set up this way and can be used as a model. Prefer a dedicated environment named for this project.
- Run the ingest for all 337 images, then the pipeline on all of them.
- Also run the pipeline directly on the public `4496763.zarr` at EBI, to show streaming from the original repository.
- Record each run's URL, duration, cost if available, data read and output size in `docs/runs.md`.
- Compare spot counts with the authors' published counts for the same images and channel. Don't expect exact agreement, because the authors used 3D detection in MATLAB. Report how well the counts correlate.

## Out of scope

- Galaxy, OMERO upload and the BBBC014 nuclei-counting workflow.
- Cell segmentation and assigning spots to cells.
- Contributing modules back to nf-core.
