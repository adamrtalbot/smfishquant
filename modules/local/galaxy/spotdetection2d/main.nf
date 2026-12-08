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
    // Detection settings come from task.ext (set from params.spot_* in conf/modules.config); the template holds the defaults, which are the tutorial values.
    template 'spot_detection_2d.py'

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'frame\\tpos_x\\tpos_y\\tscale\\tradius\\tintensity\\n' > ${prefix}.tsv
    echo '"${task.process}": {}' > versions.yml
    """
}
