#!/usr/bin/env nextflow
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    nf-core/smfishquant
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    Github : https://github.com/nf-core/smfishquant
    Website: https://nf-co.re/smfishquant
    Slack  : https://nfcore.slack.com/channels/smfishquant
----------------------------------------------------------------------------------------
*/

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT FUNCTIONS / MODULES / SUBWORKFLOWS / WORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { SMFISHQUANT  } from './workflows/smfishquant'
include { INGEST       } from './workflows/ingest'
include { PIPELINE_INITIALISATION } from './subworkflows/local/utils_nfcore_smfishquant_pipeline'
include { PIPELINE_COMPLETION     } from './subworkflows/local/utils_nfcore_smfishquant_pipeline'
include { getGenomeAttribute      } from './subworkflows/local/utils_nfcore_smfishquant_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    GENOME PARAMETER VALUES
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

// TODO nf-core: Remove this line if you don't need a FASTA file
//   This is an example of how to use getGenomeAttribute() to fetch parameters
//   from igenomes.config using `--genome`
params.fasta = getGenomeAttribute('fasta')

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    NAMED WORKFLOWS FOR PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// WORKFLOW: Run main analysis pipeline depending on type of input
//
workflow NFCORE_SMFISHQUANT {

    take:
    samplesheet // channel: samplesheet read in from --input

    main:

    //
    // WORKFLOW: Run pipeline
    //
    SMFISHQUANT (
        samplesheet,
        params.channel,
        params.z,
        params.projection,
        params.multiqc_config,
        params.multiqc_logo,
        params.multiqc_methods_description,
        params.outdir,
    )
    emit:
    io             = SMFISHQUANT.out.io             // channel: [ val(meta), path(io.json) ]
    spots          = SMFISHQUANT.out.spots          // channel: [ val(meta), path(tsv) ]
    labels_tif     = SMFISHQUANT.out.labels_tif     // channel: [ val(meta), path(labels.tif) ]
    labels_zarr    = SMFISHQUANT.out.labels_zarr    // channel: [ val(meta), path(labels.ome.zarr) ]
    overlay        = SMFISHQUANT.out.overlay        // channel: [ val(meta), path(png) ]
    summary        = SMFISHQUANT.out.summary        // channel: path(spot_summary.tsv)
    multiqc_report = SMFISHQUANT.out.multiqc_report // channel: /path/to/multiqc_report.html
    versions_yml   = SMFISHQUANT.out.versions_yml   // channel: path(software_versions.yml)
}
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow {

    main:
    //
    // SUBWORKFLOW: Run initialisation tasks
    //
    PIPELINE_INITIALISATION (
        params.version,
        params.validate_params,
        params.monochrome_logs,
        args,
        params.outdir,
        params.input,
        params.help,
        params.help_full,
        params.show_hidden,
        params.mode,
        params.ingest_manifest ?: "${projectDir}/assets/idr0047_manifest.tsv"
    )

    def ch_io          = channel.empty()
    def ch_spots       = channel.empty()
    def ch_labels_tif  = channel.empty()
    def ch_labels_zarr = channel.empty()
    def ch_overlay     = channel.empty()
    def ch_summary     = channel.empty()
    def multiqc_report = channel.empty()
    def versions_yml   = channel.empty()
    if (params.mode in ['ingest', 'full']) {
        //
        // WORKFLOW: Copy raw images, convert them to OME-Zarr and write a samplesheet
        //
        INGEST (
            PIPELINE_INITIALISATION.out.ingest_manifest,
            params.ingest_source,
            params.ingest_images,
            params.outdir
        )
    }
    if (params.mode != 'ingest') {
        //
        // WORKFLOW: Run main workflow on --input (analysis) or on the Zarr that INGEST wrote (full)
        //
        NFCORE_SMFISHQUANT (
            params.mode == 'full' ? INGEST.out.locations : PIPELINE_INITIALISATION.out.samplesheet
        )
        ch_io          = NFCORE_SMFISHQUANT.out.io
        ch_spots       = NFCORE_SMFISHQUANT.out.spots
        ch_labels_tif  = NFCORE_SMFISHQUANT.out.labels_tif
        ch_labels_zarr = NFCORE_SMFISHQUANT.out.labels_zarr
        ch_overlay     = NFCORE_SMFISHQUANT.out.overlay
        ch_summary     = NFCORE_SMFISHQUANT.out.summary
        multiqc_report = NFCORE_SMFISHQUANT.out.multiqc_report
        versions_yml   = NFCORE_SMFISHQUANT.out.versions_yml
    }
    //
    // SUBWORKFLOW: Run completion tasks
    //
    PIPELINE_COMPLETION (
        params.email,
        params.email_on_fail,
        params.plaintext_email,
        params.outdir,
        params.monochrome_logs,
        multiqc_report
    )

    publish:
    io          = ch_io
    spots       = ch_spots
    labels_tif  = ch_labels_tif
    labels_zarr = ch_labels_zarr
    overlay     = ch_overlay
    versions    = versions_yml
    summary     = ch_summary
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOW OUTPUTS: per-image results under <outdir>/<image_id>/
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

output {
    io {
        path { meta, _io -> "${meta.id}/" }
    }
    spots {
        path { meta, _tsv -> "${meta.id}/" }
    }
    labels_tif {
        path { meta, _tif -> "${meta.id}/" }
    }
    labels_zarr {
        path { meta, _zarr -> "${meta.id}/" }
    }
    overlay {
        path { meta, _png -> "${meta.id}/" }
    }
    versions {
        path 'pipeline_info'
    }
    summary {
        path 'summary'
    }
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
