process PLACEHOLDER {
    tag "${meta.id}"
    label 'process_single'

    container 'quay.io/nf-core/ubuntu:22.04'

    input:
    tuple val(meta), val(zarr)

    output:
    tuple val(meta), path("*.txt"), emit: txt

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    echo "${zarr}" > ${prefix}.txt
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.txt
    """
}
