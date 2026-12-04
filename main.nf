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

include { SMFISHQUANT             } from './workflows/smfishquant'
include { CONVERT_RAW             } from './workflows/convert_raw'
include { WRITE_SAMPLESHEET       } from './subworkflows/local/write_samplesheet'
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
// WORKFLOW: Detect spots in each image of the samplesheet
//
workflow NFCORE_SMFISHQUANT {

    take:
    samplesheet // channel: [ val(meta), val(zarr) ], one row per image to analyse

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
        params.convert_only,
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
        params.show_hidden
    )

    //
    // WORKFLOW: Copy (http, ftp) and convert the samplesheet's raw rows to OME-Zarr
    //
    CONVERT_RAW (
        PIPELINE_INITIALISATION.out.raw,
        params.outdir
    )

    if (params.convert_only) {
        PIPELINE_INITIALISATION.out.raw
            .count()
            .filter { n -> n == 0 }
            .subscribe { _n -> log.warn "--convert_only: the samplesheet has no raw rows, so there is nothing to convert. Only the samplesheet is written." }
    }

    //
    // WORKFLOW: Detect spots in the zarr rows and in the converted raw rows (read from the conversion task's output)
    //
    NFCORE_SMFISHQUANT (
        PIPELINE_INITIALISATION.out.zarr.mix(CONVERT_RAW.out.locations)
    )

    //
    // SUBWORKFLOW: Write the samplesheet of the OME-Zarr this run used (converted rows at their published location)
    //
    WRITE_SAMPLESHEET (
        PIPELINE_INITIALISATION.out.zarr.mix(CONVERT_RAW.out.published),
        params.outdir
    )

    //
    // SUBWORKFLOW: Run completion tasks
    //
    PIPELINE_COMPLETION (
        params.email,
        params.email_on_fail,
        params.plaintext_email,
        params.outdir,
        params.monochrome_logs,
        NFCORE_SMFISHQUANT.out.multiqc_report
    )

    publish:
    io          = NFCORE_SMFISHQUANT.out.io
    spots       = NFCORE_SMFISHQUANT.out.spots
    labels_tif  = NFCORE_SMFISHQUANT.out.labels_tif
    labels_zarr = NFCORE_SMFISHQUANT.out.labels_zarr
    overlay     = NFCORE_SMFISHQUANT.out.overlay
    versions    = NFCORE_SMFISHQUANT.out.versions_yml
    summary     = NFCORE_SMFISHQUANT.out.summary
    samplesheet = WRITE_SAMPLESHEET.out.samplesheet
    raw_images  = CONVERT_RAW.out.raw
    zarr        = CONVERT_RAW.out.omezarr
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOW OUTPUTS: per-image results under <outdir>/<image_id>/, samplesheet_zarr.csv in <outdir>,
    copied raw images under <outdir>/raw/<dataset>/, converted OME-Zarr under <outdir>/zarr/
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
    samplesheet {
        path '.'
    }
    raw_images {
        // raw/<dataset>/, or raw/<image_id>/ for a row without a dataset
        path { meta, _raw -> "raw/${meta.dataset ?: meta.id}/" }
    }
    zarr {
        path 'zarr'
    }
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
