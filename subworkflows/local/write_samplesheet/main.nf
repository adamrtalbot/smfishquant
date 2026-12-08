//
// Write <outdir>/samplesheet_zarr.csv: one row per image of the run, with the OME-Zarr location a later run can read
// and the analysis and effective plane lists of the row (items separated by ';'), so a later run with no plane
// parameters analyses the same planes of each image the same way
//

include { samplesheetToList } from 'plugin/nf-schema'

workflow WRITE_SAMPLESHEET {

    take:
    ch_rows // channel: [ val(meta), val(zarr) ], zarr rows as resolved and converted rows as published; meta.planes the row's effective plane lists
    outdir  //  string: output directory, where the output block publishes samplesheet_zarr.csv

    main:

    def ch_samplesheet = ch_rows
        .map { meta, zarr ->
            // spot rows write channel, z, t and projection; nuclei rows nuclei_channel and nuclei_z
            def planes = meta.planes.collectEntries { k, values -> [ k, values.join(';') ] }
            def plane_cells = meta.analysis == 'nuclei'
                ? [ '', '', '', '', planes.channel, planes.z ]
                : [ planes.channel, planes.z, planes.t, planes.projection, '', '' ]
            ([ meta.id, zarr, meta.dataset ?: '', meta.timepoint ?: '', meta.replicate ?: '', meta.analysis ?: '' ] + plane_cells).join(',')
        }
        .collectFile(
            name: 'samplesheet_zarr.csv',
            seed: 'image_id,zarr,dataset,timepoint,replicate,analysis,channel,z,t,projection,nuclei_channel,nuclei_z',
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
