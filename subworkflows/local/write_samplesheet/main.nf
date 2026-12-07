//
// Write <outdir>/samplesheet_zarr.csv: one row per image of the run, with the OME-Zarr location a later run can read
// and the analysis of the row, so a later run analyses each image the same way
//

include { samplesheetToList } from 'plugin/nf-schema'

workflow WRITE_SAMPLESHEET {

    take:
    ch_rows // channel: [ val(meta), val(zarr) ], zarr rows as resolved and converted rows as published
    outdir  //  string: output directory, where the output block publishes samplesheet_zarr.csv

    main:

    def ch_samplesheet = ch_rows
        .map { meta, zarr ->
            [ meta.id, zarr, meta.dataset ?: '', meta.timepoint ?: '', meta.replicate ?: '', meta.analysis ?: '' ].join(',')
        }
        .collectFile(
            name: 'samplesheet_zarr.csv',
            seed: 'image_id,zarr,dataset,timepoint,replicate,analysis',
            newLine: true,
            sort: true
        )
        .map { sheet ->
            // Same check as --input, so the written samplesheet is known to be valid input
            def rows = samplesheetToList(sheet, "${projectDir}/assets/schema_input.json")
            def written = "${outdir.toString().replaceAll('/+$', '')}/samplesheet_zarr.csv"
            log.info "Samplesheet ${written}: ${rows.size()} images, valid against assets/schema_input.json\n    To analyse these OME-Zarr again without converting: nextflow run ${workflow.manifest.name ?: projectDir} -profile <docker/singularity/...> --input ${written} --outdir <results>"
            sheet
        }

    emit:
    samplesheet = ch_samplesheet // channel: path(samplesheet_zarr.csv)
}
