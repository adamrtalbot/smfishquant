# Full-size verification: 337 ingested idr0047 images and the public EBI OME-Zarr

> [!NOTE]
> Runs recorded here before 2026-12-04 used `--mode ingest|full|analysis`, `--ingest_manifest`, `--ingest_source`, `--ingest_images` and `-profile test_full_ingest`, which no longer exist. The records are unchanged. Equivalent new commands: `--mode ingest` is `--input assets/samplesheet_idr0047_raw.csv --convert_only`; `--mode full` is `--input <samplesheet with raw rows>`; `-profile test_full_ingest` is `-profile test_full --convert_only`; the analysis of converted images is `--input <outdir>/samplesheet_zarr.csv`. See [usage](usage.md#migrating-from---mode).

Date: 2026-12-03. Pipeline commit `73a38e1` (branch `factory/1f8066cf`: local `main` at `b76975f` plus the one-row EBI samplesheet and the `OMEZARR_READPLANE` fix below). Seqera Platform workspace `scidev/testing`, compute environment `smfishquant-london-fusion`, Nextflow 26.04.0, work dir `s3://scidev-playground-eu-west-2/smfishquant/work`. Settings: channel `TMR`, default (tutorial) spot values, absolute threshold 0.25 and boundary 10. Run URLs, durations, costs and sizes are in [runs.md](runs.md).

| Run                             | What                                                                                                    | Outdir (`s3://scidev-playground-permanent/smfishquant/results/`) | Result                           |
| ------------------------------- | ------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- | -------------------------------- |
| `smfishquant-full-z10-2`        | `--input` the 337-row ingested samplesheet (then `-profile test_full`, now `test_full_idr0047`), z = 10 | `idr0047_z10/`                                                   | succeeded, 1,629 tasks, 0 failed |
| `smfishquant-full-max-2`        | the same with `--projection max`                                                                        | `idr0047_max/`                                                   | succeeded, 1,645 tasks, 0 failed |
| `smfishquant-ebi-4496763-z10-2` | `assets/samplesheet_ebi_4496763.csv`: the public `4496763.zarr` over https                              | `ebi_4496763/z10/`                                               | succeeded                        |
| `smfishquant-ebi-4496763-max-2` | the same with `--projection max`                                                                        | `ebi_4496763/max/`                                               | succeeded                        |

The EBI runs take their samplesheet from the cloned repository through a launch config, `params.input = "${projectDir}/assets/samplesheet_ebi_4496763.csv"`, because the Factory host cannot write to S3.

## 1. All 337 images succeed in both plane modes

The first attempts (`smfishquant-full-z10-1`, `smfishquant-full-max-1`, commit `f1bb99b`) failed: all 337 `OMEZARR_READPLANE` tasks in each failed and nothing else ran. Task log (4496759):

```
File ".../zarr/core.py", line 242, in _load_metadata_nosync
    self._compressor = get_codec(compressor)
File "numcodecs/blosc.pyx", line 569, in numcodecs.blosc.Blosc.__init__
TypeError: __init__() got an unexpected keyword argument 'typesize'
```

bioformats2raw 0.12.1, which the ingest uses, writes `"typesize" : 2` in each array's Blosc compressor config. numcodecs 0.15.1 in the reader container does not accept that key, and zarr 2.18.7 requires numcodecs < 0.16, so a container upgrade would mean moving to zarr 3. The public IDR zarr has no `typesize`, and neither does the committed test fixture, so no earlier test caught this. **Fix** (`73a38e1`): `CountingStore` removes `typesize` from a Blosc `.zarray` when it reads it. Blosc keeps the type size in every chunk's own header, so decoding does not need the key and the pixels are unchanged. The byte counts in `io.json` are still those of the stored object. A new module test reads `tests/data/synthetic_ingested.ome.zarr`, which is bioformats2raw 0.12.1 run on `tests/data/synthetic_companion` (13 KB; 5D, 4 chunks per plane, `typesize` set). It checks that the plane is pixel-equal to page z = 1 of the source TIFF `synth_C0.ome.tif`. The test fails without the fix with the same `TypeError` and passes with it. All 5 `OMEZARR_READPLANE` tests pass.

After the fix, both full-size runs completed every task:

| Mode | `OMEZARR_READPLANE` | CLAHE | spot detection | label + overlay (only images with spots) | spot TSVs / summary rows published | images with 0 spots |
| ---- | ------------------- | ----- | -------------- | ---------------------------------------- | ---------------------------------- | ------------------- |
| z10  | 337 / 337           | 337   | 337            | 308 + 308                                | 337 / 337                          | 29                  |
| max  | 337 / 337           | 337   | 337            | 316 + 316                                | 337 / 337                          | 21                  |

Labels and overlays are made only for images with at least one spot, by design (see [output.md](output.md)). Both summaries are committed as `docs/evidence/full_size/spot_summary_{z10,max}.tsv`.

## 2. Ingest preserved the pixels: the EBI and ingested 4496763 spot tables are byte-identical

| Mode | Ingested copy (`idr0047_*/4496763/4496763.spots.tsv`) | Public EBI zarr (`ebi_4496763/*/4496763/4496763.spots.tsv`) | `cmp`     |
| ---- | ----------------------------------------------------- | ----------------------------------------------------------- | --------- |
| z10  | md5 `8e20be2fdb8621c4ff2a85cc933c1044`, 1 spot        | md5 `8e20be2fdb8621c4ff2a85cc933c1044`                      | identical |
| max  | md5 `c16a24efeaffd19a5781769233110f6d`, 1 spot        | md5 `c16a24efeaffd19a5781769233110f6d`                      | identical |

The two sources differ in layout. The public zarr is 4D (`c, z, y, x`), one chunk per plane, made by OMERO. The ingested copy is 5D (`t, c, z, y, x`), 4 chunks per plane, made by bioformats2raw from the raw TIFF. The spot tables still agree byte for byte in both modes. The intensity column is a mean over CLAHE pixels, so a change of even one pixel value inside a spot would very likely change it.

## 3. 4496770, TMR z = 10, tutorial values: 3 spots, equal to Galaxy

| Source                                                                                                                                  | Spots |
| --------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| Galaxy tools' own scripts at the pinned versions (`tests/data/expected/4496770_spots_tutorial.tsv`, [verification.md](verification.md)) | **3** |
| Pipeline, run `smfishquant-full-z10-2`, ingested copy (`idr0047_z10/4496770/4496770.spots.tsv`)                                         | **3** |
| Tutorial text                                                                                                                           | 1649  |

The pipeline's spot table is **byte-identical** to the Galaxy expected table (md5 `96fff710d397da0084a2d0d203fb78de`). The count matches exactly. The tutorial's 1649 is not reproduced, for the reasons in [verification.md](verification.md): the tutorial's table cannot have come from the settings it lists. With maximum projection the pipeline finds 8 spots on this image. The authors report 3,056 STL1 mRNA over the image's 118 cells.

## 4. Correlation with the authors' per-image STL1 (TMR) counts

**Source.** The authors' counts are per cell, pooled per time point, in `<dataset>/#3_Results/Result_<dataset>_RNA_TMR_total.csv` on the EBI FTP (located in [data_facts.md](data_facts.md#the-authors-mrna-counts-in-the-processed-data)). `docs/evidence/full_size/authors_counts.py` reads that file and every image's `#2_Analyzed_images/M_Lab_<image>_CellInfo.csv`, one row per segmented cell. It splits each time-point column into consecutive blocks of each image's cell count in image-number order, and sums each block. It accepts a time point only when its images' cell counts add up to the number of cells in the column. Output: `docs/evidence/full_size/authors_counts.tsv`.

- **270 images** pass that check: all of Exp1_rep1, Exp1_rep2, Exp2_rep1 and Exp2_rep2.
- **All 67 Exp2_rep3 images fail it.** For example, at 0 min the five images' CellInfo files hold 833 cells, but the column holds 686. The 1 min column is also missing there (the header reads `NaNmin`; these are the 4 images that exist in neither IDR nor the FTP). Exp2_rep3 counts cannot be assigned to images, so they are left out rather than guessed.

**Result** (`docs/evidence/full_size/compare.py`, output `correlation.json`, plot `docs/evidence/full_size/scatter.png`):

| Plane mode | n   | Pearson r | Spearman r | Pipeline spots: total / median / max per image | Images with 0 spots |
| ---------- | --- | --------- | ---------- | ---------------------------------------------- | ------------------- |
| z = 10     | 270 | **0.500** | **0.448**  | 589 / 1 / 20 (all 337 images)                  | 29                  |
| max        | 270 | **0.226** | **0.534**  | 769 / 1 / 25 (all 337 images)                  | 21                  |

![Pipeline spot count against the authors' STL1 count per image](evidence/full_size/scatter.png)

Both modes correlate positively and moderately with the authors' counts. z = 10 is the better linear fit and the maximum projection the better rank fit. Exact agreement was not expected, and the gap is large. With the tutorial threshold (0.25), the pipeline finds a median of 1 spot per image, while the authors count hundreds to tens of thousands of mRNA per image with 3D detection in MATLAB over segmented cells. The Pearson r for max projection is pulled down by a few images with many projected spots and low authors' counts: z depth varies from 25 to 32 planes between images ([data_facts.md](data_facts.md)), and bright out-of-focus structure adds up in a projection. The low counts follow from the default threshold that the user chose. The workflow-file values (0.05 / 5) find 1,076 spots on 4496770, and are the selectable alternative (`--spot_abs_threshold 0.05 --spot_boundary 5`).

## 5. Chunk-selective reading at scale

Each `io.json` lists every key the reader fetched and its stored size. `compare.py` joins them with each image's stored size from `aws s3 ls --recursive` of `s3://scidev-playground-permanent/smfishquant/idr0047/zarr/`. Per-image output: `docs/evidence/full_size/io_per_image.tsv` (674 rows) and `stored_sizes.tsv`.

| Mode | Chunks read per image                                | Bytes read: median per image / total (337 images) | Stored: median per image (all levels) / total | Fraction read: median / max / total |
| ---- | ---------------------------------------------------- | ------------------------------------------------- | --------------------------------------------- | ----------------------------------- |
| z10  | 4 (one plane = 4 chunks of 1024²) in every image     | 5,671,657 B / 1,895,012,698 B (1.90 GB)           | 743,932,636 B / 252,587,970,292 B (253 GB)    | 0.76 % / 0.88 % / **0.75 %**        |
| max  | 4 × z: 100, 104, 112 or 128 (z depth 25, 26, 28, 32) | 141,487,043 B / 47,704,290,443 B (47.7 GB)        | same                                          | 18.9 % / 21.2 % / **18.9 %**        |

The z = 10 reader fetches only `.zattrs`, the level-0 `.zarray` and the 4 chunks of the TMR plane. The maximum projection fetches exactly the TMR channel at level 0: 4 × z chunks, about a quarter of level 0, which is about 75 % of all levels. It reads no other channel and no lower-resolution level. The public EBI zarr gives the same picture: 5,775,788 B (1 chunk, 0.78 % of its 739,547,806 B) for z = 10 and 141,435,677 B (25 chunks, 19.1 %) for max.

**Platform task I/O.** `docs/evidence/full_size/platform_readplane_tasks.tsv` has Platform's metrics for each `OMEZARR_READPLANE` task. `readBytes` (Fusion) is 0 for every task, because the zarr URL is a `val` that the script reads over the network with s3fs, not a staged file. `rchar` is about 17.06 MB in both modes (median 17,062,079 B for z10 and 17,062,259 B for max), even though max fetches 25 times more chunk bytes. So `rchar` reflects reading the Python libraries and not the S3 fetches. The reader's own `io.json` is therefore the measure of data read. Reader tasks took a median of 1.2 s (z10) and 9.4 s (max), with peak RSS ≤ 119 MB.

## Reproduce

```bash
# authors' per-image counts (EBI FTP over http, ~6 min with back-off)
python3 -I docs/evidence/full_size/authors_counts.py assets/idr0047_manifest.tsv > docs/evidence/full_size/authors_counts.tsv
# run outputs and stored sizes
aws s3 sync s3://scidev-playground-permanent/smfishquant/results/idr0047_z10/ res/z10/ --exclude '*' --include '*/*.io.json' --include 'summary/*'   # same for idr0047_max
aws s3 ls --recursive s3://scidev-playground-permanent/smfishquant/idr0047/zarr/ > zarr_ls.txt
# comparison (numpy, matplotlib)
python3 docs/evidence/full_size/compare.py --authors docs/evidence/full_size/authors_counts.tsv \
  --summary z10=res/z10/summary/spot_summary.tsv --summary max=res/max/summary/spot_summary.tsv \
  --io z10=<dir of z10 io.json files> --io max=<dir of max io.json files> --listing zarr_ls.txt --outdir docs/evidence/full_size
```

Existing tools checked before writing the comparison scripts: nf-snapshot and nf-diff compare a run with a committed snapshot or with another run. Neither computes correlations with an external table or joins reader logs with S3 object sizes, so the two short scripts above do that.
