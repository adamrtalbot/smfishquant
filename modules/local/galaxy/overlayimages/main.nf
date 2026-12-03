process GALAXY_OVERLAYIMAGES {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_scikit-image_matplotlib_tifffile_pruned:9e62703d55767e29"

    input:
    tuple val(meta), path(clahe), path(labels)

    output:
    tuple val(meta), path("*.png"), emit: png
    tuple val("${task.process}"), val('galaxy overlay_images'), val('0.0.4+galaxy4'), topic: versions, emit: versions_galaxy
    tuple val("${task.process}"), val('scikit-image'), eval("python -c 'import skimage; print(skimage.__version__)'"), topic: versions, emit: versions_skimage

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    // The Galaxy tool's own script with the GTN workflow's settings: contours, thickness 2, red, no labels.
    """
    python ${moduleDir}/templates/overlay_images.py ${clahe} ${labels} ${prefix}.png \\
        --method seg_contour --thickness 2 --color '#ff0000' --label_color '#ffff00'
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.png
    """
}
