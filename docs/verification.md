# Verification

Expected outputs come from the Galaxy tools' own scripts at the pinned versions (`docs/galaxy_tools.md`), run by `tests/data/make_expected.sh` on the committed fixtures (`docs/data_facts.md`). The pipeline's own output is never the reference.

## Expected outputs (`tests/data/expected/`)

| Input plane | raw | CLAHE | spots, tutorial (0.25 / 10) | spots, workflow (0.05 / 5) | labels + overlay |
|---|---|---|---|---|---|
| fixture, `5-TMR` z=10 (256×256) | `fixture_TMR_z10_raw.tif` | `fixture_TMR_z10_clahe.tif` | 19 | 3,975 | both sets |
| fixture, `5-TMR` max over z 0–24 (`numpy.max` of the raw planes) | `fixture_TMR_max_raw.tif` | `fixture_TMR_max_clahe.tif` | **0** (empty table) | 3,558 | workflow set only (see below) |
| 4496770, `5-TMR` z=10 (2048×2048) | committed input `tests/data/4496770_TMR_z10.tif` | `4496770_clahe.json` only: `[2048, 2048]`, `uint16`, md5 `8e986178b9aaf51699a57ce84f536651` | **3** | 1,076 | not made |

Counts are in `tests/data/expected/spot_counts.tsv` (rows after the header). `points2labelimage` uses the plane's own shape (256×256 on the crop). The overlay is drawn on the CLAHE image, thickness 2, red.

With the tutorial values the max projection gives no spots, and Galaxy's `points2labelimage` 0.4+galaxy0 fails on the resulting empty table (`pandas.errors.EmptyDataError`), so no tutorial-value label image or overlay exists for it. Run `smfishquant-fixtures-2` showed that no 256×256 window of 4496763 has more than 2 (approximate) max-projection spots with these values (`docs/data_facts.md`), so no crop avoids this. The max-projection path is covered by the workflow-value outputs.

`bash tests/data/make_expected.sh && git diff --exit-code -- tests/data/expected` reproduces every file byte for byte (checked twice on the Factory host, 278 s wall time with cached environments; the 4496770 workflow-value spot table alone takes about 265 s, because the Galaxy script runs a full-plane distance transform per spot).

## IDR 4496770, TMR z=10, tutorial values: 3 spots, against the tutorial's 1649

| | Spots |
|---|---|
| Tutorial text (*"The TSV output will have 1649 lines, meaning 1649 spots detected!"*) | 1649 |
| Galaxy tools at the pinned versions, absolute threshold 0.25, boundary 10 (`tests/data/expected/4496770_spots_tutorial.tsv`) | **3** |
| Same, workflow-file values: absolute threshold 0.05, boundary 5 (`4496770_spots_workflow.tsv`) | 1,076 |

The tutorial's count cannot be reproduced with the parameters it states. The evidence below rules out the input plane, the z-index base, the channel, CLAHE and the scikit-image version, and puts the difference in the spot-detection settings of the tutorial author's run.

1. **Same plane.** The 4496770 raw OME-TIFF has `DimensionOrder="XYCZT"`, `SizeC=4`, `SizeZ=25`, channels `3-CY5`, `5-TMR`, `1-DAPI`, `7-TRANS`, so page 41 = (c 1 `5-TMR`, z 10). In run `smfishquant-fixtures-1`, all 50 planes read from 4496763's OME-Zarr (made by OMERO from the same kind of file) equal page `c + 4·z` of its raw TIFF, so OMERO's and therefore `idr_download_by_ids`' (c, z) is the raw file's (c, z). `idr_download_by_ids` 0.45 takes z 0-based (*"first slice is 0"*), so the tutorial's z = 10 is this plane. Running CLAHE and `blob_log` with the tutorial values (scikit-image 0.21 for both steps, an approximation of the Galaxy CLAHE step) on every `5-TMR` and `3-CY5` plane (z 0–24) of the raw file gives at most 10 spots (TMR z 12), so no other z or channel explains 1649.
2. **Same CLAHE image and the same detections.** The tutorial's screenshot of its TSV (`topics/imaging/images/2d_spot_detection/TSV_output.png` in training-material) shows 16 rows. All 16 `(pos_x, pos_y)` appear in our workflow-value table. For the 2 rows where both runs give a radius that rounds to 5 (`333, 806` and `200, 119`), the `intensity` (mean of the CLAHE image over the disk) is identical: 26899.23 and 16441.40. For the other 14, ours have radius 5.66 (rounded to 6), so the means differ. Galaxy's CLAHE output therefore equals ours.
3. **Galaxy's own run matches ours exactly with the workflow values.** The GTN workflow test (`2025_2D_spot_detection-tests.yml`: IDR 4496770, `5-TMR`, z `'10'`, workflow values 0.05 / 5, thickness 2) commits Galaxy's overlay PNG for 4496770. `tests/data/investigation/compare_gtn_overlay.sh` rebuilds the overlay from `tests/data/4496770_TMR_z10.tif` with the vendored scripts and finds the **red contour mask pixel-identical** to Galaxy's: 64,386 red pixels and 621 contour components in both. Only the grey background differs, because the committed PNG is reduced to a 7-colour palette. Output: `tests/data/investigation/compare_gtn_overlay.out`. So plane reading, CLAHE, `spot_detection_2d`, `points2labelimage` and `overlay_images` at the pinned versions reproduce Galaxy's own result on this image.
4. **Not the scikit-image version.** `blob_log` on our CLAHE image with threshold 0.25, sigma 1–2 gives the same 3 spots with scikit-image 0.21.0 (pinned) and 0.25.2 (current tool pin), and also with a single sigma of 1.6.
5. **What the tutorial's table shows.** Every row in the screenshot has `scale 1.60`, `radius 4.53`. With `min_scale 1`, `max_scale 2`, `blob_log` (10 sigmas, `numpy.linspace(1, 2, 10)`) cannot return 1.60, and our tables have 1.89–2.00 for the same spots. With threshold 0.25 only 3 positions pass in any configuration we tried. So the table and the 1649 came from a run with other spot-detection settings than the tutorial lists (a lower threshold, a different scale range, or another tool revision). This cannot be pinned down further without the author's Galaxy history.

**Consequence:** with the default (tutorial) values, the pipeline detects about 3 spots on 4496770 and almost none on maximum projections, so the 337-image comparison with the authors' counts would have very little signal. The workflow-file values (0.05 / 5) are the set that reproduces Galaxy's own published test output. A question ticket asks the user whether to keep the tutorial values as the default.
