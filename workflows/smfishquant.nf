/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { DETECT_SPOTS           } from '../subworkflows/local/detect_spots'
include { SEGMENT_NUCLEI         } from '../subworkflows/local/segment_nuclei'
include { SPOTSUMMARY            } from '../modules/local/spotsummary/main'
include { NUCLEISUMMARY          } from '../modules/local/nucleisummary/main'
include { MULTIQC                } from '../modules/nf-core/multiqc/main'
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { paramsSummaryMultiqc   } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_smfishquant_pipeline'
include { planeTuples             } from '../subworkflows/local/utils_nfcore_smfishquant_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

// Summary row order: image, channel, projection, then z and t as numbers (so z2 comes before z10; 'max' has no z)
def comparePlanes(Map a, Map b) {
    def ka = planeSortKey(a)
    def kb = planeSortKey(b)
    def first = (0..<ka.size()).collect { i -> ka[i] <=> kb[i] }.find { c -> c != 0 }
    return first ?: 0
}

def planeSortKey(Map meta) {
    return [ meta.image_id.toString(), meta.channel.toString(), meta.projection.toString(),
             meta.z.toString().isNumber() ? meta.z.toString().toBigDecimal() : -1.0, meta.t.toString().isNumber() ? meta.t.toString().toBigDecimal() : -1.0 ]
}

workflow SMFISHQUANT {

    take:
    ch_samplesheet // channel: [ val(meta), val(zarr) ], one per image; zarr is a URL or path string, never staged;
                   // meta.analysis is 'spots' or 'nuclei', meta.planes the row's effective plane lists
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
    def ch_features = channel.empty()
    def ch_summary = channel.empty()
    def ch_multiqc_report = channel.empty()
    def ch_analysis_mqc = channel.empty()

    if (!convert_only) {
        // One wide tuple per requested plane of each image: [ meta, zarr, channel, z, t, projection ], meta.id
        // '<image_id>_<plane>'. Each samplesheet row names its analysis (assets/schema_input.json fills 'spots'
        // when the column is absent or empty).
        def ch_by_analysis = ch_samplesheet
            .flatMap { meta, zarr -> planeTuples(meta, zarr) }
            .branch { meta, _zarr, _channel, _z, _t, _projection ->
                spots: meta.analysis == 'spots'
                nuclei: meta.analysis == 'nuclei'
            }

        //
        // SUBWORKFLOW: Per-plane reading, CLAHE, spot detection, label image and overlay
        //
        DETECT_SPOTS(ch_by_analysis.spots)

        //
        // SUBWORKFLOW: Per-plane reading, CLAHE, Gaussian, Otsu, connected components and object features
        // (WorkflowHub 1259); nuclei planes are at time point 0, without projection
        //
        SEGMENT_NUCLEI(ch_by_analysis.nuclei)

        ch_io = DETECT_SPOTS.out.io.mix(SEGMENT_NUCLEI.out.io)
        ch_spots = DETECT_SPOTS.out.spots
        ch_labels_tif = DETECT_SPOTS.out.labels_tif.mix(SEGMENT_NUCLEI.out.labels_tif)
        ch_labels_zarr = DETECT_SPOTS.out.labels_zarr.mix(SEGMENT_NUCLEI.out.labels_zarr)
        ch_overlay = DETECT_SPOTS.out.overlay
        ch_features = SEGMENT_NUCLEI.out.features

        //
        // MODULE: One table row per spot image (count and intensity statistics), published and shown in MultiQC;
        // runs only when there are spot rows
        //
        SPOTSUMMARY(
            DETECT_SPOTS.out.spots
                .toSortedList { a, b -> comparePlanes(a[0], b[0]) }
                .filter { rows -> rows.size() > 0 }
                .map { rows -> [ rows.collect { meta, _tsv -> meta }, rows.collect { _meta, tsv -> tsv } ] }
        )

        //
        // MODULE: One table row per nuclei image (object count, area and intensity statistics), published and shown in MultiQC;
        // runs only when there are nuclei rows
        //
        NUCLEISUMMARY(
            SEGMENT_NUCLEI.out.features
                .toSortedList { a, b -> comparePlanes(a[0], b[0]) }
                .filter { rows -> rows.size() > 0 }
                .map { rows -> [ rows.collect { meta, _tsv -> meta }, rows.collect { _meta, tsv -> tsv } ] }
        )
        ch_summary = SPOTSUMMARY.out.tsv.mix(NUCLEISUMMARY.out.tsv)
        ch_analysis_mqc = SPOTSUMMARY.out.mqc.mix(NUCLEISUMMARY.out.mqc)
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
    io             = ch_io          // channel: [ val(meta), path(io.json) ], spot and nuclei rows
    spots          = ch_spots       // channel: [ val(meta), path(tsv) ], spot rows
    labels_tif     = ch_labels_tif  // channel: [ val(meta), path(labels.tif) ], spot and nuclei rows
    labels_zarr    = ch_labels_zarr // channel: [ val(meta), path(labels.ome.zarr) ], spot and nuclei rows
    overlay        = ch_overlay     // channel: [ val(meta), path(png) ]
    features       = ch_features    // channel: [ val(meta), path(features.tsv) ]
    summary        = ch_summary         // channel: path(spot_summary.tsv), path(nuclei_summary.tsv)
    multiqc_report = ch_multiqc_report // channel: /path/to/multiqc_report.html
    versions_yml   = ch_collated_versions        // channel: path(software_versions.yml), published to pipeline_info/
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
