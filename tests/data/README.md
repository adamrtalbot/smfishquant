# Test data

| Path | What | Made by |
|---|---|---|
| `fixture.ome.zarr` | NGFF 0.4 crop of IDR 4496763 (`3-CY5`, `5-TMR`; 25 z; 256×256) | `make_fixtures/main.nf` |
| `fixture_v3.ome.zarr` | Zarr v3 / OME-Zarr 0.5 copy of `fixture.ome.zarr` (same axes c,z,y,x, shape, values, channels, scale; `ome` key in `zarr.json`); level 0 sharded (`sharding_indexed`, inner chunk 1×1×256×256, shard 1×5×256×256) | `make_fixtures/make_zarr_variants.py` |
| `fixture_t.ome.zarr` | NGFF 0.4 / Zarr v2, axes t,c,z,y,x, shape 3×2×5×64×64, one chunk per (t,c,z) plane, `/` separator. Frame t, z j = `fixture.ome.zarr` z t+j, crop y 96, x 160 (size 64) | `make_fixtures/make_zarr_variants.py` |
| `zarr_variants.md5` | md5 of every file in both fixtures; `cd tests/data && md5sum -c zarr_variants.md5` | `make_fixtures/make_zarr_variants.py` (pinned env: `make_fixtures/zarr_variants.lock.txt`; rerun with `--out DIR` and compare manifests) |
| `4496770_TMR_z10.tif` | IDR 4496770, `5-TMR`, z=10 (0-based), 2048×2048 uint16 | `make_fixtures/main.nf` |
| `fixture_check.json` | that run's checks, plane mapping and bytes read | `make_fixtures/main.nf` |
| `expected/` | Galaxy-tool expected outputs | `bash tests/data/make_expected.sh` |
| `make_expected/galaxy/` | vendored Galaxy tool scripts (MIT) at pinned commits | |
| `make_expected/envs/` | conda env files from the tool XML pins (`*.yml`) and their locks (`*.lock.txt`) | |
| `synthetic_companion/` | raw-row (conversion) test input: `synth.companion.ome` with 2 BinaryOnly OME-TIFFs (channels `TMR`, `DAPI`; 3 z; 64×48; PhysicalSize X/Y/Z 0.11/0.13/0.2 µm) and a one-row `samplesheet_synthetic.csv` (image ID 9000001, `raw` relative to the samplesheet) | `python3 tests/data/make_synthetic_companion.py` (stdlib only, byte-reproducible) |

Provenance: `fixture.ome.zarr` is cut (y 768, x 1792) from the public OME-Zarr of IDR image 4496763 (idr0047 `Exp1_rep1_0min_im1`); `4496770_TMR_z10.tif` is one plane of the raw idr0047 image 4496770 (`Exp1_rep1_10min_im1`, the GTN tutorial image). Galaxy tool versions and pinned commits: `make_expected/galaxy/README.md`. Size cap: `du -sb tests/data` ≤ 26,214,400 bytes.
