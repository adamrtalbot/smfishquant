# Galaxy tools of the reference analysis

The reference is the GTN workflow `2025_2D_spot_detection` ([workflow file](https://github.com/galaxyproject/training-material/blob/main/topics/imaging/tutorials/2D-spot-detection/workflows/2025_2D_spot_detection.ga), [workflow test](https://github.com/galaxyproject/training-material/blob/main/topics/imaging/tutorials/2D-spot-detection/workflows/2025_2D_spot_detection-tests.yml), [tutorial](https://training.galaxyproject.org/training-material/topics/imaging/tutorials/2D-spot-detection/tutorial.html)), read on 2026-12-03.

The tools' scripts are vendored unmodified in `tests/data/make_expected/galaxy/` (MIT) and run by `tests/data/make_expected.sh` in conda environments built from the XML pins (`tests/data/make_expected/envs/*.yml`, resolved and locked in `*.lock.txt`).

## Versions, commits and conda requirements

Source: <https://github.com/BMCV/galaxy-image-analysis>. For each version, the pinned commit is the last commit in which the tool XML carries that exact version (`@TOOL_VERSION@+galaxy@VERSION_SUFFIX@`), which is the revision the Tool Shed serves for the version. Later commits bump the version.

| Tool                                                      | Galaxy version | Commit                                                  | XML requirements                                                                                   | Resolved in the lock (conda)                                                                                          |
| --------------------------------------------------------- | -------------- | ------------------------------------------------------- | -------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `2d_histogram_equalization` (`ip_histogram_equalization`) | 0.18.1+galaxy0 | `f2f372c6865096092d729c9ed9b8ac6af23e68f7` (2025-04-22) | scikit-image 0.18.1, numpy 1.23.3, tifffile 2020.10.1, giatools 0.1                                | python 3.9.23, scikit-image 0.18.1, numpy 1.23.3, tifffile 2020.10.1, giatools 0.1.2, scipy 1.13.1                    |
| `spot_detection_2d` (`ip_spot_detection_2d`)              | 0.1+galaxy0    | `f2f372c6865096092d729c9ed9b8ac6af23e68f7` (2025-04-22) | giatools 0.2.0, numpy 1.26.4, pandas 1.2.4, scikit-image 0.21, tifffile 2024.6.18                  | python 3.9.23, giatools 0.2, numpy 1.26.4, pandas 1.2.4, scikit-image 0.21.0, tifffile 2024.6.18, scipy 1.13.1        |
| `points2labelimage` (`ip_points_to_label`)                | 0.4+galaxy0    | `f2f372c6865096092d729c9ed9b8ac6af23e68f7` (2025-04-22) | scikit-image 0.21, numpy 1.26.4, pandas 1.2.4, tifffile 2024.6.18, giatools 0.3.1                  | python 3.9.23, same versions, giatools 0.3.1                                                                          |
| `overlay_images` (`ip_overlay_images`)                    | 0.0.4+galaxy4  | `ff603a379ea97d7c7cdf2f424d92dbbca865bae4` (2025-07-21) | scikit-image 0.18.1, matplotlib 3.3.4, tifffile 2020.10.1, numpy 1.21, pillow 10.4.0, giatools 0.1 | python 3.9.23, scikit-image 0.18.1, matplotlib 3.3.4, tifffile 2020.10.1, numpy 1.21.6, pillow 10.4.0, giatools 0.1.2 |

Notes:

- The XMLs do not pin python. Python 3.9 is the newest that `pandas 1.2.4` and `scikit-image 0.18.1` support, so all four envs use it.
- Conda reads `giatools=0.1` as `0.1.*` and `numpy=1.21` as `1.21.*`, as Galaxy's conda resolver does: the locks hold giatools 0.1.2 and numpy 1.21.6.
- Between the first and the last commit of `spot_detection_2d` 0.1+galaxy0 the script changed: `55e4840` (2024-09-24) implemented the `boundary` parameter, which earlier 0.1+galaxy0 commits accepted and ignored. The pinned commit applies it. Commits after `1e11896` change only test data names.
- `idr_download_by_ids` 0.45 (step 1, replaced by the OME-Zarr reader) is in <https://github.com/galaxyproject/tools-iuc/tree/main/tools/idr_download>; its last 0.45 commit is `c463311a8056f1adeb6599a4a44d4236981096fc`.

## Parameters

Values from the workflow file's `tool_state`, the workflow test and the tutorial, compared with README.md (now the requirements).

| #   | Tool                                     | Parameter                              | Workflow file                                                             | Tutorial                                       | README                              | Used by make_expected.sh                                             |
| --- | ---------------------------------------- | -------------------------------------- | ------------------------------------------------------------------------- | ---------------------------------------------- | ----------------------------------- | -------------------------------------------------------------------- |
| 1   | idr_download_by_ids 0.45                 | channel                                | workflow input "Channel to analyze" (no default); workflow test: `5-TMR`  | `5-TMR`                                        | `5-TMR`                             | fixture channel labelled `5-TMR`                                     |
| 1   |                                          | z-plane                                | workflow input "z-stack" (integer ≥ 0, no default); workflow test: `'10'` | `10`                                           | 10                                  | 10 (0-based)                                                         |
| 1   |                                          | frame                                  | `"frame": "0"`                                                            | `0`                                            | 0                                   | single frame                                                         |
| 1   |                                          | region                                 | `original: TIFF` (single channel, single plane), whole plane              | whole plane                                    |                                     | whole plane (4496770) or the 256×256 crop                            |
| 2   | 2d_histogram_equalization 0.18.1+galaxy0 | `h_type`                               | `clahe`                                                                   | CLAHE                                          | CLAHE                               | `clahe`                                                              |
| 3   | spot_detection_2d 0.1+galaxy0            | `frame_1st` / `frame_end`              | 1 / 0                                                                     | 1 / 0                                          |                                     | 1 / 0                                                                |
| 3   |                                          | `filter_type`                          | `LoG`                                                                     | Laplacian of Gaussian                          | LoG                                 | `LoG`                                                                |
| 3   |                                          | `min_scale` / `max_scale`              | 1.0 / 2.0                                                                 | 1 / 2                                          | 1–2                                 | 1.0 / 2.0                                                            |
| 3   |                                          | `abs_threshold`                        | **0.05**                                                                  | **0.25**                                       | both, default per user answer: 0.25 | both sets: `tutorial` 0.25, `workflow` 0.05                          |
| 3   |                                          | `rel_threshold`                        | 0.0                                                                       | 0                                              | 0                                   | 0.0                                                                  |
| 3   |                                          | `boundary`                             | **5**                                                                     | **10**                                         | both, default 10                    | `tutorial` 10, `workflow` 5                                          |
| 4   | points2labelimage 0.4+galaxy0            | `shapex` / `shapey`                    | 2048 / 2048                                                               | 2048 / 2048                                    | 2048 × 2048                         | the plane's own shape: 256 × 256 on the crop, 2048 × 2048 on 4496770 |
| 4   |                                          | `has_header` / `swap_xy` / `binary`    | true / false / false                                                      | Yes / No / No                                  | header, no swap, not binary         | `--has_header True` only                                             |
| 5   | overlay_images 0.0.4+galaxy4             | `method`                               | `seg_contour`                                                             | Segmentation contours over image               | contours                            | `seg_contour`                                                        |
| 5   |                                          | `thickness`                            | **2**                                                                     | **1**                                          | 2                                   | 2                                                                    |
| 5   |                                          | `color` / `show_label` / `label_color` | `#ff0000` / false / `#ffff00`                                             | red / No / –                                   | red                                 | same as workflow file                                                |
| 5   |                                          | inputs                                 | im1 = CLAHE output, im2 = label image                                     | `RNA_input_normalized.tiff`, `RNA_labels.tiff` | normalised image                    | CLAHE output, label image                                            |

Differences, quoted:

- Spot detection. Workflow file: `"abs_threshold": "0.05", "boundary": "5"`. Tutorial: _"Minimum filter response (absolute)": `0.25`_ and _"Image boundary": `10`_. The tool XML defaults are also 0.25 and 10. The user chose the tutorial values as the pipeline default; the workflow values stay a selectable set.
- Overlay thickness. Workflow file: `"thickness": "2"`. Tutorial: _"Contour thickness": `1`_. README and the expected outputs follow the workflow file (2).
- The tutorial's overlay step names the label map as _"output of Convert binary image to label map"_, a tool the workflow does not use; the workflow file connects the `points2labelimage` output. The workflow file is followed.
- The tutorial says _"The TSV output will have 1649 lines, meaning 1649 spots detected!"_. See `docs/verification.md` for the measured count and whether the header line is counted.
- CLAHE has no parameters in the workflow beyond `h_type`. The script calls `skimage.exposure.equalize_adapthist(img)` with its defaults in scikit-image 0.18.1: `kernel_size=None` (1/8 of each image dimension), `clip_limit=0.01`, `nbins=256`. Because the kernel follows the image size, CLAHE on a 256×256 crop is not the crop of CLAHE on the full plane; expected outputs are always made on the same plane the pipeline gets.

### Channel `5-TMR`

`5-TMR` is the OMERO/OME-Zarr channel label of the TMR channel (TAMRA-labelled probes against STL1 mRNA) in idr0047. The labels in `4496763.zarr` are `3-CY5`, `5-TMR`, `1-DAPI`, `7-TRANS` (see `docs/data_facts.md`); the study annotation names the channels `TRANS`, `DAPI`, `TMR`, `CY5`. `idr_download_by_ids` matches the name case-insensitively against the full label (`find_channel_index`), so in Galaxy `TMR` would not match `5-TMR` (idr0047 bulk annotations have no `Channels` entry to fall back on). README asks for channel `TMR` by name as the pipeline default; the plane reader must therefore define how `TMR` matches `5-TMR`.

### z and frame indices are 0-based

In `idr_download_by_ids` 0.45 (`idr_download_by_ids.py`, commit `c463311`), `--z-stack` is documented as _"index of the slice to retrive data for (first slice is 0)"_ and `--frame` as _"index of the frame to retrive data for (first frame is 0)"_. The values go unchanged (after clamping to `[0, SizeZ-1]`) to OMERO `pixels.getTile(theZ=z, theT=t, theC=c, ...)`, which is 0-based. So the tutorial's z = 10 is the 11th plane. The pipeline's `z` is 0-based too, and equals the OME-Zarr `z` index.

## Outputs

- **CLAHE output dtype: `uint16`.** The script converts with `skimage.util.img_as_uint` and saves a TIFF with `tifffile` (`tests/data/expected/4496770_clahe.json` records `"dtype": "uint16"`).
- **Spot TSV** (tab-separated, header row, floats written with `%.2f`), columns in order:
  `frame` (1-based frame of the stack), `pos_x`, `pos_y` (rounded integer pixel coordinates), `scale` (sigma of the LoG response), `radius` (`scale * sqrt(2) * 2`), `intensity`.
  **`intensity` is the mean of the CLAHE image (uint16 values, not the raw plane) over a disk of radius `round(radius)` around `(pos_y, pos_x)`.** A table with no detections is an empty file without a header.
- **Label image**: uint16 TIFF of the given shape; spot _i_ (1-based row order) is a disk of label _i_ with the spot's radius; overlapping areas are split by watershed.
- **Overlay**: RGB8 PNG. The CLAHE uint16 image is converted with `img // 256`, and 2-px red contours (`where='center'`) are drawn for each label.
