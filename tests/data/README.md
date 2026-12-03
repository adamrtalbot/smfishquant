# Test data

| Path | What | Made by |
|---|---|---|
| `fixture.ome.zarr` | NGFF 0.4 crop of IDR 4496763 (`3-CY5`, `5-TMR`; 25 z; 256×256) | `make_fixtures/main.nf` on Seqera Platform |
| `4496770_TMR_z10.tif` | IDR 4496770, `5-TMR`, z=10 (0-based), 2048×2048 uint16 | `make_fixtures/main.nf` on Seqera Platform |
| `fixture_check.json` | that run's checks, plane mapping and bytes read | `make_fixtures/main.nf` |
| `expected/` | Galaxy-tool expected outputs | `bash tests/data/make_expected.sh` |
| `make_expected/galaxy/` | vendored Galaxy tool scripts (MIT) at pinned commits | |
| `make_expected/envs/` | conda env files from the tool XML pins (`*.yml`) and their locks (`*.lock.txt`) | |
| `investigation/` | evidence for `docs/verification.md` | |

Provenance, md5s and Platform run URLs: `docs/data_facts.md`, `docs/runs.md`. Tool versions and parameters: `docs/galaxy_tools.md`. Size cap: `du -sb tests/data` ≤ 26,214,400 bytes.
