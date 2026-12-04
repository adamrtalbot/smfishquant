process SPOTSUMMARY {
    tag "spot_summary"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "community.wave.seqera.io/library/python_giatools_numpy_pandas_pruned:5a1ec5605060b0cf"

    input:
    // metas and tsvs are two lists of equal length and order: spot table i belongs to metas[i]
    tuple val(metas), path(tsvs)

    output:
    path "${prefix}.tsv", emit: tsv
    path "${prefix}_mqc.tsv", emit: mqc
    path "versions.yml", topic: versions, emit: versions

    script:
    prefix = task.ext.prefix ?: 'spot_summary'
    def tsv_list = tsvs instanceof List ? tsvs : [tsvs]
    // one record per image: the meta columns and the name of its staged spot table
    // keep falsy but valid values (z 0, timepoint 0) instead of turning them into ''
    def rows_json = groovy.json.JsonOutput.toJson(
        [metas, tsv_list].transpose().collect { meta, tsv ->
            [meta.id] + ['dataset', 'timepoint', 'replicate', 'channel', 'z'].collect { key -> meta[key] == null ? '' : meta[key] } + [tsv.name]
        }
    )
    // base64 keeps the JSON safe inside the string literal that the template renders
    rows_b64 = rows_json.bytes.encodeBase64().toString()
    template('spotsummary.py')

    stub:
    prefix = task.ext.prefix ?: 'spot_summary'
    """
    printf 'image_id\\tdataset\\ttimepoint\\treplicate\\tchannel\\tz\\tspot_count\\tintensity_mean\\tintensity_median\\tintensity_sd\\tintensity_min\\tintensity_max\\n' > ${prefix}.tsv
    cp ${prefix}.tsv ${prefix}_mqc.tsv
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: stub
    END_VERSIONS
    """
}
