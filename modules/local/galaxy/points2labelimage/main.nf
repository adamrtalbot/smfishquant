process GALAXY_POINTS2LABELIMAGE {
    tag "$meta.id"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/43/430ef03c403d29ec93c2ef1e59027c3c58e81020aad7b59d3abb772140dcc841/data'
        : 'community.wave.seqera.io/library/python_scikit-image_numpy_pandas_pruned:c099563b1e858899'}"

    input:
    tuple val(meta), path(spots), path(plane)

    output:
    tuple val(meta), path("*.labels.tif")      , emit: tif
    tuple val(meta), path("*.labels.ome.zarr") , emit: zarr
    tuple val("${task.process}"), val('galaxy-points2labelimage'), val('0.4+galaxy0'), topic: versions, emit: versions_points2labelimage
    tuple val("${task.process}"), val('ome-zarr'), val('0.9.0'), topic: versions, emit: versions_omezarr

    when:
    task.ext.when == null || task.ext.when

    script:
    template 'points2labelimage.py'

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.labels.tif
    mkdir ${prefix}.labels.ome.zarr
    echo '{"zarr_format": 2}' > ${prefix}.labels.ome.zarr/.zgroup
    """
}
