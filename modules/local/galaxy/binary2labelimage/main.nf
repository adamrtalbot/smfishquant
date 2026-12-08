process GALAXY_BINARY2LABELIMAGE {
    tag "$meta.id"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'oras://community.wave.seqera.io/library/python_scikit-image_numpy_pandas_pruned:49d017edde9d4685'
        : 'community.wave.seqera.io/library/python_scikit-image_numpy_pandas_pruned:2893767183bd2e80'}"

    input:
    tuple val(meta), path(binary)

    output:
    tuple val(meta), path("*.labels.tif")      , emit: labels_tif
    tuple val(meta), path("*.labels.ome.zarr") , emit: labels_zarr
    path "versions.yml"                         , topic: versions, emit: versions

    script:
    template 'binary2labelimage.py'

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.labels.tif
    mkdir ${prefix}.labels.ome.zarr
    echo '{"zarr_format": 2}' > ${prefix}.labels.ome.zarr/.zgroup
    echo '"${task.process}": {}' > versions.yml
    """
}
