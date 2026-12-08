# Vendored Galaxy tool scripts (MIT)

Unmodified copies of the Galaxy tools' own scripts and XML wrappers from
<https://github.com/BMCV/galaxy-image-analysis> (licence: `LICENSE.md` in this folder).
`tests/data/make_expected.sh` (spot detection) and `tests/data/make_expected_nuclei.sh` (WorkflowHub 1259
nuclei steps) run them to make the independent expected outputs.

| Tool (version) | Folder | Commit |
|---|---|---|
| `2d_histogram_equalization` 0.18.1+galaxy0 | `2d_histogram_equalization/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `spot_detection_2d` 0.1+galaxy0 | `spot_detection_2d/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `points2labelimage` 0.4+galaxy0 | `points2labelimage/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `overlay_images` 0.0.4+galaxy4 | `overlay_images/` | ff603a379ea97d7c7cdf2f424d92dbbca865bae4 |
| `ip_filter_standard` (2d_simple_filter) 1.12.0+galaxy1 | `2d_simple_filter/` | 60a63e82a9fe0277a9e0ced934a4a5fe50d77cee |
| `ip_threshold` (2d_auto_threshold) 0.18.1+galaxy3 | `2d_auto_threshold/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `ip_binary_to_labelimage` (binary2labelimage) 0.5+galaxy0 | `binary2labelimage/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `ip_2d_feature_extraction` 0.18.1+galaxy0 | `2d_feature_extraction/` | e79e7a2b6201f81be6dea687b77d1a5e1ab1ad56 |

Each commit is the last one in which the tool XML carries that version, so it is the revision
the Tool Shed serves for the version.
`filter_image.py` is identical at 60a63e8 and f2f372c (only the XML name and `.shed.yml` changed), and
`2d_feature_extraction.py` is identical at e79e7a2, f2f372c and c86a1b9.
