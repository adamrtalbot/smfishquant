#!/usr/bin/env nextflow
/*
 * Copy raw idr0047 TIFFs from the EBI FTP to S3 for investigation (not committed, not a fixture).
 * Launched on Seqera Platform with --main-script tests/data/make_fixtures/fetch_raw.nf.
 * params.files: comma-separated paths below 20181016-ftp/, '#' written as %23.
 */

params.files = 'Exp1_rep1/%231_Raw_Images/Exp1_rep1_10min_im1.tif'
params.outdir = null

process FETCH_RAW {
    tag "${rel}"
    container 'community.wave.seqera.io/library/python_numpy_zarr_numcodecs_pruned:9f807e124c32d066'
    cpus 1
    memory '2 GB'
    publishDir params.outdir ?: "s3://scidev-playground-eu-west-2/smfishquant/fixtures/${workflow.runName}/raw", mode: 'copy'

    input:
    val rel

    output:
    path '*.tif'
    path '*.md5'

    script:
    def name = rel.tokenize('/')[-1]
    """
    python - <<'PY'
import hashlib, requests
# ftp.ebi.ac.uk:443 sometimes refuses connections from AWS; fall back to http
for base in ("https", "http"):
    url = base + "://ftp.ebi.ac.uk/pub/databases/IDR/idr0047-neuert-yeastmRNA/20181016-ftp/${rel}"
    h = hashlib.md5()
    try:
        with requests.get(url, stream=True, timeout=600) as r, open("${name}", "wb") as fh:
            r.raise_for_status()
            for b in r.iter_content(1 << 20):
                h.update(b)
                fh.write(b)
        break
    except requests.exceptions.ConnectionError as e:
        print(url, e)
else:
    raise SystemExit("download failed")
open("${name}.md5", "w").write(h.hexdigest() + "  ${name}\\n")
PY
    """
}

workflow {
    FETCH_RAW(channel.fromList(params.files.tokenize(',')))
}
