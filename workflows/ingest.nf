/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { ARIA2                  } from '../modules/nf-core/aria2/main'
include { BIOFORMATS2RAW         } from '../modules/nf-core/bioformats2raw/main'
include { samplesheetToList      } from 'plugin/nf-schema'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    INGEST: copy raw images, convert them to OME-Zarr and write an analysis samplesheet
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow INGEST {

    take:
    ch_manifest // channel: [ val(meta), val(companion) ], companion is relative to source
    source      //  string: base URL (http, https, ftp: files are copied) or path (local, s3: used in place)
    images      //  string: comma-separated image IDs to ingest, or null for every manifest row
    outdir      //  string: output directory

    main:

    def selected = images ? images.toString().tokenize(',')*.trim() : []
    def source_base = source.toString().replaceAll('/+$', '')

    // [ meta, [ relative paths ] ]: the file bioformats2raw opens, then the files a companion .ome references
    def ch_images = ch_manifest
        .filter { meta, _companion -> !selected || meta.id in selected }
        .map { meta, companion -> [ meta, imageFiles(source_base, companion.toString()) ] }

    def ch_raw
    if (source_base ==~ /^(https?|ftp):\/\/.+/) {
        //
        // MODULE: copy each file from the remote source (published to ${outdir}/raw/<dataset>/)
        //
        // One task per file; n_files lets each image go on to conversion as soon as its own files are copied
        ARIA2(
            ch_images.flatMap { meta, files ->
                files.collect { rel -> [ meta + [ n_files: files.size() ], "${source_base}/${encodeUrlPath(rel)}".toString() ] }
            }
        )
        ch_raw = ARIA2.out.downloaded_file
            .map { meta, downloaded -> [ groupKey(meta.findAll { k, _v -> k != 'n_files' }, meta.n_files), downloaded ] }
            .groupTuple()
            .map { key, files -> [ key.getGroupTarget(), companionFirst(files) ] }
    } else {
        ch_raw = ch_images.map { meta, files ->
            [ meta, companionFirst(files.collect { rel -> file("${source_base}/${rel}", checkIfExists: true) }) ]
        }
    }

    //
    // MODULE: convert each image to OME-Zarr (published to ${outdir}/zarr/<image_id>.ome.zarr)
    //
    BIOFORMATS2RAW(ch_raw)

    //
    // Samplesheet for the analysis mode. bioformats2raw writes the image (series 0) to <zarr>/0.
    //
    def zarr_base = outdir ==~ /^[a-z][a-z0-9+.-]*:\/\/.+/
        ? outdir.toString().replaceAll('/+$', '')
        : file(outdir).toAbsolutePath().toString()
    def ch_published = BIOFORMATS2RAW.out.omezarr
        .map { meta, zarr ->
            [ [ id: meta.id, dataset: meta.dataset, timepoint: meta.timepoint, replicate: meta.replicate ], "${zarr_base}/zarr/${zarr.name}/0".toString() ]
        }
    // [ meta, location ]: input of the analysis in --mode full. This is the task's own output (its work
    // directory), not the published copy: the publishDir copy runs on a separate transfer thread and Nextflow
    // does not order it before downstream tasks, so reading <outdir>/zarr could race with it (on an s3://
    // --outdir in particular). The task output is complete when the value is emitted, so the order is a channel dependency.
    def ch_locations = BIOFORMATS2RAW.out.omezarr
        .map { meta, zarr ->
            def uri = zarr.toUriString()
            [ [ id: meta.id, dataset: meta.dataset, timepoint: meta.timepoint, replicate: meta.replicate ], (uri.startsWith('file:') ? zarr.toString() : uri) + '/0' ]
        }
    // The samplesheet lists the published locations (<outdir>/zarr/<id>.ome.zarr/0)
    def ch_samplesheet = ch_published
        .map { meta, location ->
            [ meta.id, location, meta.dataset, meta.timepoint, meta.replicate ].join(',')
        }
        .collectFile(
            name: 'samplesheet_zarr.csv',
            storeDir: outdir,
            seed: 'image_id,zarr,dataset,timepoint,replicate',
            newLine: true,
            sort: true
        )
        .map { sheet ->
            // Same check as --input in the analysis mode, so the samplesheet is known to be valid
            def rows = samplesheetToList(sheet, "${projectDir}/assets/schema_input.json")
            log.info "Ingest samplesheet ${sheet}: ${rows.size()} images, valid against assets/schema_input.json\n    Next, detect spots on these images: nextflow run ${workflow.manifest.name ?: projectDir} -profile <docker/singularity/...> --input ${sheet} --outdir <results>"
            sheet
        }

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic('versions')
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }
    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by: 0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }
    softwareVersionsToYAML(topic_versions.versions_file)
        .mix(topic_versions_string)
        .collectFile(
            storeDir: "${outdir}/pipeline_info",
            name: 'nf_core_smfishquant_ingest_software_versions.yml',
            sort: true,
            newLine: true
        )

    emit:
    omezarr     = BIOFORMATS2RAW.out.omezarr // channel: [ val(meta), path(ome.zarr) ]
    locations   = ch_locations               // channel: [ val(meta), val(zarr location) ], task output, input of the analysis
    samplesheet = ch_samplesheet             // channel: path(samplesheet_zarr.csv)
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// Relative paths of the files of one image: the entry file and, for a companion .ome,
// the files its TiffData/UUID elements name (same folder as the companion)
//
def imageFiles(String source_base, String companion) {
    if (!companion.endsWith('.companion.ome')) {
        return [ companion ]
    }
    def location = source_base ==~ /^(https?|ftp):\/\/.+/
        ? "${source_base}/${encodeUrlPath(companion)}"
        : "${source_base}/${companion}"
    def xml = file(location, checkIfExists: true).text
    def folder = companion.contains('/') ? companion.substring(0, companion.lastIndexOf('/') + 1) : ''
    def referenced = (xml =~ /FileName="([^"]+)"/).collect { m -> "${folder}${m[1]}".toString() }.unique()
    return [ companion ] + referenced
}

//
// Percent-encode the characters of the idr0047 FTP paths that are not valid in a URL path (e.g. '#')
//
def encodeUrlPath(String path) {
    return path.tokenize('/').collect { segment -> URLEncoder.encode(segment, 'UTF-8').replace('+', '%20') }.join('/')
}

//
// Stage order for bioformats2raw: the companion .ome first (the file it opens), then by name
//
def companionFirst(files) {
    return files.toSorted { a, b ->
        (a.name.endsWith('.companion.ome') ? 0 : 1) <=> (b.name.endsWith('.companion.ome') ? 0 : 1) ?: a.name <=> b.name
    }
}
