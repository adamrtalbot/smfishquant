/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { DETECT_SPOTS           } from '../subworkflows/local/detect_spots'
include { SPOTSUMMARY            } from '../modules/local/spotsummary/main'
include { MULTIQC                } from '../modules/nf-core/multiqc/main'
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { paramsSummaryMultiqc   } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_smfishquant_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow SMFISHQUANT {

    take:
    ch_samplesheet // channel: [ val(meta), val(zarr) ], zarr is a URL or path string, never staged
    channel_label  // string: channel to analyse, e.g. 'TMR'
    z_index        // integer: 0-based z-plane, used when projection is 'none'
    t_index        // integer: 0-based time point
    projection     // string: 'none' or 'max'
    multiqc_config
    multiqc_logo
    multiqc_methods_description
    outdir
    convert_only   // boolean: stop after the conversion, no analysis and no MultiQC

    main:

    def ch_versions = channel.empty()
    def ch_multiqc_files = channel.empty()
    def ch_io = channel.empty()
    def ch_spots = channel.empty()
    def ch_labels_tif = channel.empty()
    def ch_labels_zarr = channel.empty()
    def ch_overlay = channel.empty()
    def ch_summary = channel.empty()
    def ch_multiqc_report = channel.empty()
    def ch_analysis_mqc = channel.empty()

    if (!convert_only) {
        //
        // SUBWORKFLOW: Per-image plane reading, CLAHE, spot detection, label image and overlay
        //
        DETECT_SPOTS(ch_samplesheet, channel_label, z_index, t_index, projection)
        ch_io = DETECT_SPOTS.out.io
        ch_spots = DETECT_SPOTS.out.spots
        ch_labels_tif = DETECT_SPOTS.out.labels_tif
        ch_labels_zarr = DETECT_SPOTS.out.labels_zarr
        ch_overlay = DETECT_SPOTS.out.overlay

        //
        // MODULE: One table row per image (count and intensity statistics), published and shown in MultiQC
        //
        SPOTSUMMARY(
            DETECT_SPOTS.out.spots
                .toSortedList { a, b -> a[0].id <=> b[0].id }
                .map { rows -> [ rows.collect { meta, _tsv -> meta }, rows.collect { _meta, tsv -> tsv } ] }
        )
        ch_summary = SPOTSUMMARY.out.tsv
        ch_analysis_mqc = SPOTSUMMARY.out.mqc
    }

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic("versions")
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }

    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by:0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }

    def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
        .mix(topic_versions_string)
        .collectFile(
            name: 'nf_core_'  +  'smfishquant_software_'  + 'mqc_'  + 'versions.yml',
            sort: true,
            newLine: true
        )

    if (!convert_only) {
        //
        // MODULE: MultiQC
        //
        ch_multiqc_files = ch_multiqc_files.mix(ch_collated_versions)
        ch_multiqc_files = ch_multiqc_files.mix(ch_analysis_mqc)
        def ch_summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")
        def ch_workflow_summary = channel.value(paramsSummaryMultiqc(ch_summary_params))
        ch_multiqc_files = ch_multiqc_files.mix(ch_workflow_summary.collectFile(name: 'workflow_summary_mqc.yaml'))
        def ch_multiqc_custom_methods_description = multiqc_methods_description
            ? file(multiqc_methods_description, checkIfExists: true)
            : file("${projectDir}/assets/methods_description_template.yml", checkIfExists: true)
        def ch_methods_description = channel.value(methodsDescriptionText(ch_multiqc_custom_methods_description))
        ch_multiqc_files = ch_multiqc_files.mix(ch_methods_description.collectFile(name: 'methods_description_mqc.yaml', sort: true))
        MULTIQC(
            ch_multiqc_files.flatten().collect().map { files ->
                [
                    [id: 'smfishquant'],
                    files,
                    multiqc_config
                        ? file(multiqc_config, checkIfExists: true)
                        : file("${projectDir}/assets/multiqc_config.yml", checkIfExists: true),
                    multiqc_logo ? file(multiqc_logo, checkIfExists: true) : [],
                    [],
                    [],
                ]
            }
        )
        ch_multiqc_report = MULTIQC.out.report.map { _meta, report -> [report] }.toList()
    }

    emit:
    io             = ch_io          // channel: [ val(meta), path(io.json) ]
    spots          = ch_spots       // channel: [ val(meta), path(tsv) ]
    labels_tif     = ch_labels_tif  // channel: [ val(meta), path(labels.tif) ]
    labels_zarr    = ch_labels_zarr // channel: [ val(meta), path(labels.ome.zarr) ]
    overlay        = ch_overlay     // channel: [ val(meta), path(png) ]
    summary        = ch_summary         // channel: path(spot_summary.tsv)
    multiqc_report = ch_multiqc_report // channel: /path/to/multiqc_report.html
    versions_yml   = ch_collated_versions        // channel: path(software_versions.yml), published to pipeline_info/
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
