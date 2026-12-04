process GALAXY_SPOTDETECTION2D {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_giatools_numpy_pandas_pruned:5a1ec5605060b0cf"

    input:
    tuple val(meta), path(plane)

    output:
    tuple val(meta), path("*.tsv"), emit: tsv
    path "versions.yml"            , topic: versions, emit: versions

    script:
    prefix = task.ext.prefix ?: "${meta.id}"
    // Detection settings come from task.ext (set from params.spot_* in conf/modules.config); defaults are the tutorial values.
    filter_type = task.ext.spot_filter ?: 'LoG'
    scale_min = task.ext.spot_scale_min != null ? task.ext.spot_scale_min : 1
    scale_max = task.ext.spot_scale_max != null ? task.ext.spot_scale_max : 2
    abs_threshold = task.ext.spot_abs_threshold != null ? task.ext.spot_abs_threshold : 0.25
    rel_threshold = task.ext.spot_rel_threshold != null ? task.ext.spot_rel_threshold : 0
    boundary = task.ext.spot_boundary != null ? task.ext.spot_boundary : 10
    template 'spot_detection_2d.py'

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'frame\\tpos_x\\tpos_y\\tscale\\tradius\\tintensity\\n' > ${prefix}.tsv
    echo '"${task.process}": {}' > versions.yml
    """
}
