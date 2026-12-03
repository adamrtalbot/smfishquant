process OMEZARR_READPLANE {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container 'community.wave.seqera.io/library/python_zarr_numcodecs_fsspec_pruned:8da1afede619198b'

    input:
    // zarr_url is a string (s3://, https:// or local path): Nextflow never stages the image directory,
    // the script fetches only the metadata keys and the chunks of the selected plane(s)
    tuple val(meta), val(zarr_url)
    val channel
    // omero.channels[].label, e.g. '5-TMR'; 'TMR' matches '5-TMR' (leading '<digits>-' ignored)
    val z
    // 0-based z index; ignored when projection is 'max'
    val projection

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
    touch ${prefix}.tif
    echo '{}' > ${prefix}.io.json
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        zarr: stub
    END_VERSIONS
    """
}
