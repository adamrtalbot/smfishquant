#!/usr/bin/env nextflow
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    adamrtalbot/smfishquant
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    Github : https://github.com/adamrtalbot/smfishquant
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
include { planeTuples             } from './subworkflows/local/utils_nfcore_smfishquant_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    GENOME PARAMETER VALUES
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

// Unused template leftover: the pipeline needs no FASTA file
params.fasta = getGenomeAttribute('fasta')

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    NAMED WORKFLOWS FOR PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// WORKFLOW: Detect spots or segment nuclei in each requested plane of each image of the samplesheet, as its 'analysis' column says
//
workflow ADAMRTALBOT_SMFISHQUANT {

    take:
    samplesheet // channel: [ val(meta), val(zarr) ], one row per image to analyse, meta.planes its effective plane lists

    main:

    //
    // WORKFLOW: Run pipeline
    //
    SMFISHQUANT (
        samplesheet,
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
    features       = SMFISHQUANT.out.features       // channel: [ val(meta), path(features.tsv) ]
    summary        = SMFISHQUANT.out.summary        // channel: path(spot_summary.tsv), path(nuclei_summary.tsv)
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

    // The converted raw rows get their plane lists back after conversion (joined by meta.id), so the plane
    // parameters stay out of the conversion tasks' hash: [ meta + [ planes ], zarr ]
    def ch_converted_locations = CONVERT_RAW.out.locations
        .map { meta, zarr -> [ meta.id, meta, zarr ] }
        .join(PIPELINE_INITIALISATION.out.raw_planes, by: 0, failOnDuplicate: true, failOnMismatch: true)
        .map { _id, meta, zarr, planes -> [ meta + [ planes: planes ], zarr ] }
    def ch_converted_published = CONVERT_RAW.out.published
        .map { meta, zarr -> [ meta.id, meta, zarr ] }
        .join(PIPELINE_INITIALISATION.out.raw_planes, by: 0, failOnDuplicate: true, failOnMismatch: true)
        .map { _id, meta, zarr, planes -> [ meta + [ planes: planes ], zarr ] }

    //
    // WORKFLOW: Analyse the zarr rows and the converted raw rows (read from the conversion task's output)
    //
    ADAMRTALBOT_SMFISHQUANT (
        PIPELINE_INITIALISATION.out.zarr.mix(ch_converted_locations)
    )

    // [ meta, zarr ]: zarr rows as resolved, converted raw rows at their published location (<outdir>/zarr/<id>.ome.zarr/0)
    def ch_zarr_written = PIPELINE_INITIALISATION.out.zarr.mix(ch_converted_published)

    //
    // SUBWORKFLOW: Write the samplesheet of the OME-Zarr this run used (converted rows at their published location)
    //
    WRITE_SAMPLESHEET (
        ch_zarr_written,
        params.outdir
    )

    //
    // One record per analysed plane of each image: samplesheet metadata, the plane, the zarr location (a String,
    // so it is not published) and its result files. Spot planes have no features; nuclei planes have no spots and
    // no overlay; spot planes without spots have no label image or overlay. Those values are null (an empty cell
    // in samples.csv). The image rows are expanded to their planes as the analysis does, so the joins pair each
    // plane id ('<image_id>_<plane>') with its own files.
    //
    def by_id = { meta, file -> [ meta.id, file ] }
    // io and label images come from both analyses
    def ch_io = ADAMRTALBOT_SMFISHQUANT.out.io
        .branch { meta, _io ->
            spots: meta.analysis == 'spots'
            nuclei: meta.analysis == 'nuclei'
        }
    def ch_labels_tif = ADAMRTALBOT_SMFISHQUANT.out.labels_tif
        .branch { meta, _labels ->
            spots: meta.analysis == 'spots'
            nuclei: meta.analysis == 'nuclei'
        }
    def ch_labels_zarr = ADAMRTALBOT_SMFISHQUANT.out.labels_zarr
        .branch { meta, _labels ->
            spots: meta.analysis == 'spots'
            nuclei: meta.analysis == 'nuclei'
        }
    def ch_rows = ch_zarr_written
        .flatMap { meta, zarr -> planeTuples(meta, zarr) }
        .map { meta, zarr, _channel, _z, _t, _projection -> [ meta.id, meta, zarr ] }
        .branch { _id, meta, _zarr ->
            spots: meta.analysis == 'spots'
            nuclei: meta.analysis == 'nuclei'
        }
    // every analysed plane has io and spots: a missing id fails the run (no analysis, so no io, under --convert_only)
    def ch_spot_samples = ch_rows.spots
        .join(ch_io.spots.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: !params.convert_only)
        .join(ADAMRTALBOT_SMFISHQUANT.out.spots.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: true)
        .join(ch_labels_tif.spots.map(by_id), by: 0, remainder: true, failOnDuplicate: true)
        .join(ch_labels_zarr.spots.map(by_id), by: 0, remainder: true, failOnDuplicate: true)
        .join(ADAMRTALBOT_SMFISHQUANT.out.overlay.map(by_id), by: 0, remainder: true, failOnDuplicate: true)
        .map { _id, meta, zarr, io, spots, labels_tif, labels_zarr, overlay ->
            [ meta, zarr, [ io: io, spots: spots, labels_tif: labels_tif, labels_zarr: labels_zarr, overlay: overlay, features: null ] ]
        }
    // every segmented plane has io, a label image and a feature table (possibly without objects)
    def ch_nuclei_samples = ch_rows.nuclei
        .join(ch_io.nuclei.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: !params.convert_only)
        .join(ch_labels_tif.nuclei.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: true)
        .join(ch_labels_zarr.nuclei.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: true)
        .join(ADAMRTALBOT_SMFISHQUANT.out.features.map(by_id), by: 0, failOnDuplicate: true, failOnMismatch: true)
        .map { _id, meta, zarr, io, labels_tif, labels_zarr, features ->
            [ meta, zarr, [ io: io, spots: null, labels_tif: labels_tif, labels_zarr: labels_zarr, overlay: null, features: features ] ]
        }
    def ch_samples = ch_spot_samples
        .mix(ch_nuclei_samples)
        .map { meta, zarr, files ->
            [
                image_id   : meta.image_id,
                plane      : meta.plane,
                channel    : meta.channel,
                z          : meta.projection == 'max' ? null : meta.z,
                t          : meta.t,
                projection : meta.projection,
                analysis   : meta.analysis,
                dataset    : meta.dataset,
                timepoint  : meta.timepoint,
                replicate  : meta.replicate,
                zarr       : zarr.toString(),
                io         : files.io,
                spots      : files.spots,
                labels_tif : files.labels_tif,
                labels_zarr: files.labels_zarr,
                overlay    : files.overlay,
                features   : files.features,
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
        ADAMRTALBOT_SMFISHQUANT.out.multiqc_report
    )

    publish:
    samples     = ch_samples
    versions    = ADAMRTALBOT_SMFISHQUANT.out.versions_yml
    summary     = ADAMRTALBOT_SMFISHQUANT.out.summary
    samplesheet = WRITE_SAMPLESHEET.out.samplesheet
    raw_images  = CONVERT_RAW.out.raw
    zarr        = CONVERT_RAW.out.omezarr
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOW OUTPUTS: per-plane results under <outdir>/<image_id>/<plane>/ indexed by <outdir>/samples.csv, samplesheet_zarr.csv in <outdir>,
    copied raw images under <outdir>/raw/<dataset>/, converted OME-Zarr under <outdir>/zarr/
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

output {
    samples {
        // no analysis under --convert_only: no samples.csv (an empty target would still write a 0-byte index)
        enabled !params.convert_only
        // every result file of a plane under <image_id>/<plane>/, with its own name; the zarr String is not published
        path { s ->
            s.io >> "${s.image_id}/${s.plane}/"
            s.spots >> "${s.image_id}/${s.plane}/"
            s.labels_tif >> "${s.image_id}/${s.plane}/"
            s.labels_zarr >> "${s.image_id}/${s.plane}/"
            s.overlay >> "${s.image_id}/${s.plane}/"
            s.features >> "${s.image_id}/${s.plane}/"
        }
        // <outdir>/samples.csv: one row per analysed plane of each image, file values as absolute published paths, null as an empty cell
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
