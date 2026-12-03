process GALAXY_SPOTDETECTION2D {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_giatools_numpy_pandas_pruned:5a1ec5605060b0cf"

    input:
    tuple val(meta), path(plane)

    output:
    tuple val(meta), path("*.tsv"), emit: tsv
    tuple val("${task.process}"), val('galaxy spot_detection_2d'), val('0.1+galaxy0'), topic: versions, emit: versions_galaxy
    tuple val("${task.process}"), val('scikit-image'), eval("python -c 'import skimage; print(skimage.__version__)'"), topic: versions, emit: versions_skimage

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    // Detection settings come from task.ext (set from params.spot_* in conf/modules.config); defaults are the tutorial values.
    def filter_type = task.ext.spot_filter ?: 'LoG'
    def scale_min = task.ext.spot_scale_min != null ? task.ext.spot_scale_min : 1
    def scale_max = task.ext.spot_scale_max != null ? task.ext.spot_scale_max : 2
    def abs_threshold = task.ext.spot_abs_threshold != null ? task.ext.spot_abs_threshold : 0.25
    def rel_threshold = task.ext.spot_rel_threshold != null ? task.ext.spot_rel_threshold : 0
    def boundary = task.ext.spot_boundary != null ? task.ext.spot_boundary : 10
    // The Galaxy tool's own script, called as in the tool XML: all frames (1, 0), then filter, scales, thresholds, boundary.
    """
    python ${moduleDir}/templates/spot_detection_2d.py \\
        ${plane} ${prefix}.tsv 1 0 \\
        ${filter_type} ${scale_min} ${scale_max} ${abs_threshold} ${rel_threshold} ${boundary}
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'frame\\tpos_x\\tpos_y\\tscale\\tradius\\tintensity\\n' > ${prefix}.tsv
    """
}
