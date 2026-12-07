process GALAXY_FEATUREEXTRACTION {
    tag "${meta.id}"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_scikit-image_pandas_numpy_pruned:40c73b9b80255b03"

    input:
    tuple val(meta), path(labels), path(raw_plane)

    output:
    tuple val(meta), path("*.features.tsv"), emit: features
    path "versions.yml"                    , topic: versions, emit: versions

    script:
    template 'feature_extraction.py'

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.features.tsv
    echo '"${task.process}": {}' > versions.yml
    """
}
