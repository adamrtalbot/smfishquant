process GALAXY_HISTOGRAMEQUALIZATION {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_scikit-image_numpy_tifffile_giatools:cd34d8be29cf3ee5"

    input:
    tuple val(meta), path(plane)

    output:
    tuple val(meta), path("*.tif"), emit: tif
    tuple val("${task.process}"), val('galaxy 2d_histogram_equalization'), val('0.18.1+galaxy0'), topic: versions, emit: versions_galaxy
    tuple val("${task.process}"), val('scikit-image'), eval("python -c 'import skimage; print(skimage.__version__)'"), topic: versions, emit: versions_skimage

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    // The Galaxy tool's own script, run as in the tool XML with h_type=clahe (the GTN workflow's only setting).
    """
    python ${moduleDir}/templates/histogram_equalization.py ${plane} ${prefix}.tif clahe
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.tif
    """
}
