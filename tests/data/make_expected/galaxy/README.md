# Vendored Galaxy tool scripts (MIT)

Unmodified copies of the Galaxy tools' own scripts and XML wrappers from
<https://github.com/BMCV/galaxy-image-analysis> (licence: `LICENSE.md` in this folder).
`tests/data/make_expected.sh` runs them to make the independent expected outputs.

| Tool (version) | Folder | Commit |
|---|---|---|
| `2d_histogram_equalization` 0.18.1+galaxy0 | `2d_histogram_equalization/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `spot_detection_2d` 0.1+galaxy0 | `spot_detection_2d/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `points2labelimage` 0.4+galaxy0 | `points2labelimage/` | f2f372c6865096092d729c9ed9b8ac6af23e68f7 |
| `overlay_images` 0.0.4+galaxy4 | `overlay_images/` | ff603a379ea97d7c7cdf2f424d92dbbca865bae4 |

Each commit is the last one in which the tool XML carries that version, so it is the revision
the Tool Shed serves for the version. See `docs/galaxy_tools.md`.
