process GALAXY_FILTERIMAGE {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_scipy_numpy_scikit-image_pruned:b5752621e93bc9a7"

    input:
    tuple val(meta), path(plane)

    output:
    tuple val(meta), path("*.tif"), emit: filtered
    path "versions.yml"           , topic: versions, emit: versions

    script:
    template 'filter_image.py'

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.tif
    echo '"${task.process}": {}' > versions.yml
    """
}
