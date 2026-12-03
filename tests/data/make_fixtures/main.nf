#!/usr/bin/env nextflow
/*
 * Standalone script that cuts the smfishquant verification fixtures from public idr0047 data.
 * Launched on Seqera Platform (workspace scidev/testing) from the repository with
 *   --main-script tests/data/make_fixtures/main.nf
 * It is not part of the pipeline. See docs/data_facts.md (Fixture provenance) and docs/runs.md.
 */

params.outdir = null

process MAKE_FIXTURES {
    tag 'idr0047'
    container 'community.wave.seqera.io/library/python_numpy_zarr_numcodecs_pruned:9f807e124c32d066'
    cpus 2
    memory '8 GB'
    time '2h'
    publishDir params.outdir ?: "s3://scidev-playground-eu-west-2/smfishquant/fixtures/${workflow.runName}", mode: 'copy'

    input:
    path script

    output:
    path 'fixture.ome.zarr'
    path '4496770_TMR_z10.tif'
    path 'fixture_check.json'
    path 'versions.txt'

    script:
    """
    python ${script} --outdir .
    python -c "import numpy, zarr, numcodecs, tifffile, skimage, requests; print('numpy', numpy.__version__); print('zarr', zarr.__version__); print('numcodecs', numcodecs.__version__); print('tifffile', tifffile.__version__); print('scikit-image', skimage.__version__); print('requests', requests.__version__)" > versions.txt
    """
}

workflow {
    MAKE_FIXTURES(file("${projectDir}/make_fixtures.py", checkIfExists: true))
}
