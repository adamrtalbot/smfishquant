process OMEZARR_READPLANE {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container 'community.wave.seqera.io/library/aiohttp_fsspec_gcsfs_numcodecs_pruned:ede543503deca061'

    input:
    // One plane of one image. zarr_url is a string (local path, https://, s3:// or gs://) of an OME-Zarr 0.4
    // (Zarr v2) or 0.5 (Zarr v3) image group: Nextflow never stages it, the script fetches only the metadata keys
    // and the chunks (or shard byte ranges) of the selected plane(s).
    // channel: omero.channels[].label, e.g. '5-TMR'; 'TMR' matches '5-TMR' (leading '<digits>-' ignored)
    // z: 0-based z index; null (ignored) for projection 'max'
    // t: 0-based time point; images without a t axis accept only 0
    // projection: 'none' or 'max'
    tuple val(meta), val(zarr_url), val(channel), val(z), val(t), val(projection)

    output:
    tuple val(meta), path("${prefix}.tif"), emit: tif
    tuple val(meta), path("${prefix}.io.json"), emit: io
    path "versions.yml", topic: versions, emit: versions

    script:
    prefix = task.ext.prefix ?: "${meta.id}"
    template('readplane.py')

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    # Record of ext.args so tests/zarr_access.nf.test can check the stub command
    # ext.args: ${task.ext.args ?: ''}
    touch ${prefix}.tif
    echo '{}' > ${prefix}.io.json
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        zarr: stub
    END_VERSIONS
    """
}
