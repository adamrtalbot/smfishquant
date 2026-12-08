# adamrtalbot/smfishquant: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0 - [2026-12-03]

Initial release of adamrtalbot/smfishquant, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- Spot detection per image (`DETECT_SPOTS`): plane reading from OME-Zarr (`OMEZARR_READPLANE`), CLAHE, LoG spot detection, label image and overlay, reproducing the Galaxy "2D spot detection" tools; per-image outputs under `<outdir>/<image_id>/`
- Nuclei segmentation (`SEGMENT_NUCLEI`), chosen per samplesheet row by the optional `analysis` column (`spots`, the default, or `nuclei`): CLAHE, Gaussian filter, Otsu threshold, connected-component labelling and per-object features, following WorkflowHub workflow 1259. The OMERO upload and annotation steps and ImageJ Analyze Particles are not reproduced.
- Parameters `--nuclei_channel` (`Channel 0`), `--nuclei_z` (0), `--nuclei_gaussian_sigma` (3.0), `--nuclei_threshold_offset` (0), `--nuclei_otsu_nbins` (256), `--nuclei_connectivity` (2) and `--nuclei_min_size` (0)
- Per-image nuclei outputs `<image_id>.labels.tif`, `<image_id>.labels.ome.zarr` and `<image_id>.features.tsv`; `summary/nuclei_summary.tsv`; a "Nuclei summary" MultiQC section
- `OMEZARR_READPLANE` reads one channel of an OME-Zarr (NGFF 0.4 or 0.5; `s3://`, `gs://`, `https://` or local) as one z-plane or a maximum projection over z, at time point `--t`, fetching only the chunks it needs and logging bytes read
- Samplesheet schema (`image_id`, `zarr`, `raw`, `dataset`, `timepoint`, `replicate`, `analysis`); each row has exactly one of `zarr` and `raw`; relative paths resolve against the samplesheet directory
- Raw rows: a raw image is copied (nf-core `wget`) if remote, converted to OME-Zarr (nf-core `bioformats2raw`) and analysed in the same run
- Plane lists: `--channel`, `--z`, `--t` (comma-separated, `a-b` ranges), `--projection` (`none`, `max` or both) and `--nuclei_channel` and `--nuclei_z`, plus per-row `channel`, `z`, `t`, `projection`, `nuclei_channel` and `nuclei_z` samplesheet columns (`;` between items). Each plane is analysed on its own and written to `<outdir>/<image_id>/<plane>/`; the summaries have one row per plane.
- Every run writes `<outdir>/samplesheet_zarr.csv`, which a later run can read as `--input`
- `<outdir>/samples.csv`: one row per analysed plane (`image_id,plane,channel,z,t,projection,analysis,dataset,timepoint,replicate,zarr,io,spots,labels_tif,labels_zarr,overlay,features`) with absolute paths to its published files; planes without spots have empty `labels_tif`, `labels_zarr` and `overlay` cells; not written with `--convert_only`
- `--convert_only`: stop after converting raw rows and writing `<outdir>/samplesheet_zarr.csv`
- `--zarr_anon` (anonymous `s3://` and `gs://` reads), `--zarr_mount` (bind mount for local OME-Zarr paths) and `--skip_zarr_check` (skip the preflight check that each `zarr` exists)
- `test_full` profile: two public idr0047 raw images, no credentials needed; optional `test_full_idr0047` profile for all 337 converted images in a private bucket
- Samplesheet of the 337 idr0047 raw images (`assets/samplesheet_idr0047_raw.csv`)
- Raw image downloads: at most 6 at a time, with retries, because `ftp.ebi.ac.uk` refuses many parallel connections
