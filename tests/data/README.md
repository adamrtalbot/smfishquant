# Test data

| Path | What | Made by |
|---|---|---|
| `fixture.ome.zarr` | NGFF 0.4 crop of IDR 4496763 (`3-CY5`, `5-TMR`; 25 z; 256×256) | `make_fixtures/main.nf` |
| `4496770_TMR_z10.tif` | IDR 4496770, `5-TMR`, z=10 (0-based), 2048×2048 uint16 | `make_fixtures/main.nf` |
| `fixture_check.json` | that run's checks, plane mapping and bytes read | `make_fixtures/main.nf` |
| `expected/` | Galaxy-tool expected outputs | `bash tests/data/make_expected.sh` |
| `make_expected/galaxy/` | vendored Galaxy tool scripts (MIT) at pinned commits | |
| `make_expected/envs/` | conda env files from the tool XML pins (`*.yml`) and their locks (`*.lock.txt`) | |
| `synthetic_companion/` | raw-row (conversion) test input: `synth.companion.ome` with 2 BinaryOnly OME-TIFFs (channels `TMR`, `DAPI`; 3 z; 64×48; PhysicalSize X/Y/Z 0.11/0.13/0.2 µm) and a one-row `samplesheet_synthetic.csv` (image ID 9000001, `raw` relative to the samplesheet) | `python3 tests/data/make_synthetic_companion.py` (stdlib only, byte-reproducible) |

Provenance: `fixture.ome.zarr` is cut (y 768, x 1792) from the public OME-Zarr of IDR image 4496763 (idr0047 `Exp1_rep1_0min_im1`); `4496770_TMR_z10.tif` is one plane of the raw idr0047 image 4496770 (`Exp1_rep1_10min_im1`, the GTN tutorial image). Galaxy tool versions and pinned commits: `make_expected/galaxy/README.md`. Size cap: `du -sb tests/data` ≤ 26,214,400 bytes.
