process GALAXY_HISTOGRAMEQUALIZATION {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_scikit-image_numpy_tifffile_giatools:cd34d8be29cf3ee5"

    input:
    tuple val(meta), path(plane)

    output:
    tuple val(meta), path("*.tif"), emit: tif
    path "versions.yml"           , topic: versions, emit: versions

    script:
    template 'histogram_equalization.py'

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.tif
    echo '"${task.process}": {}' > versions.yml
    """
}
