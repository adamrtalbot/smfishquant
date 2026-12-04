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

    // [ meta, zarr ]: zarr rows as resolved, converted raw rows at their published location (<outdir>/zarr/<id>.ome.zarr/0)
    def ch_zarr_written = PIPELINE_INITIALISATION.out.zarr.mix(CONVERT_RAW.out.published)

    //
    // SUBWORKFLOW: Write the samplesheet of the OME-Zarr this run used (converted rows at their published location)
    //
    WRITE_SAMPLESHEET (
        ch_zarr_written,
        params.outdir
    )

    //
    // One record per analysed image: samplesheet metadata, the zarr location (a String, so it is not published)
    // and its result files. Images without spots have no label image or overlay: those values are null.
    //
    def by_id = { meta, file -> [ meta.id, file ] }
    def ch_samples = ch_zarr_written
        .map { meta, zarr -> [ meta.id, meta, zarr ] }
        // every analysed image has io and spots: a missing id fails the run (no analysis, so no io, under --convert_only)
        .join(NFCORE_SMFISHQUANT.out.io.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: !params.convert_only)
        .join(NFCORE_SMFISHQUANT.out.spots.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: true)
        .join(NFCORE_SMFISHQUANT.out.labels_tif.map(by_id), by: 0, remainder: true, failOnDuplicate: true)
        .join(NFCORE_SMFISHQUANT.out.labels_zarr.map(by_id), by: 0, remainder: true, failOnDuplicate: true)
        .join(NFCORE_SMFISHQUANT.out.overlay.map(by_id), by: 0, remainder: true, failOnDuplicate: true)
        .map { _id, meta, zarr, io, spots, labels_tif, labels_zarr, overlay ->
            [
                image_id   : meta.id,
                dataset    : meta.dataset,
                timepoint  : meta.timepoint,
                replicate  : meta.replicate,
                zarr       : zarr.toString(),
                io         : io,
                spots      : spots,
                labels_tif : labels_tif,
                labels_zarr: labels_zarr,
                overlay    : overlay,
            ]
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
        NFCORE_SMFISHQUANT.out.multiqc_report
    )

    publish:
    samples     = ch_samples
    versions    = NFCORE_SMFISHQUANT.out.versions_yml
    summary     = NFCORE_SMFISHQUANT.out.summary
    samplesheet = WRITE_SAMPLESHEET.out.samplesheet
    raw_images  = CONVERT_RAW.out.raw
    zarr        = CONVERT_RAW.out.omezarr
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOW OUTPUTS: per-image results under <outdir>/<image_id>/ indexed by <outdir>/samples.csv, samplesheet_zarr.csv in <outdir>,
    copied raw images under <outdir>/raw/<dataset>/, converted OME-Zarr under <outdir>/zarr/
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

output {
    samples {
        // no analysis under --convert_only: no samples.csv (an empty target would still write a 0-byte index)
        enabled !params.convert_only
        // every result file of an image under <image_id>/, with its own name; the zarr String is not published
        path { s ->
            s.io >> "${s.image_id}/"
            s.spots >> "${s.image_id}/"
            s.labels_tif >> "${s.image_id}/"
            s.labels_zarr >> "${s.image_id}/"
            s.overlay >> "${s.image_id}/"
        }
        // <outdir>/samples.csv: one row per analysed image, file values as absolute published paths, null as an empty cell
        index {
            path 'samples.csv'
            header true
        }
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
