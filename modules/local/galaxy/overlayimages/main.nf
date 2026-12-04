process GALAXY_OVERLAYIMAGES {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_scikit-image_matplotlib_tifffile_pruned:9e62703d55767e29"

    input:
    tuple val(meta), path(clahe), path(labels)

    output:
    tuple val(meta), path("${prefix}.png"), emit: png
    path "versions.yml", topic: versions, emit: versions

    script:
    prefix = task.ext.prefix ?: "${meta.id}"
    template('overlay_images.py')

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.png
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        galaxy overlay_images: 0.0.4+galaxy4
        scikit-image: stub
    END_VERSIONS
    """
}
