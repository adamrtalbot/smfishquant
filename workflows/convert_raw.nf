/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { ARIA2          } from '../modules/nf-core/aria2/main'
include { BIOFORMATS2RAW } from '../modules/nf-core/bioformats2raw/main'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    CONVERT_RAW: copy the raw images of the samplesheet's 'raw' rows and convert them to OME-Zarr
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow CONVERT_RAW {

    take:
    ch_raw // channel: [ val(meta), val(raw) ], raw is an http(s)://, ftp:// or s3:// URL (already encoded) or an absolute path
    outdir //  string: output directory

    main:

    // [ meta, [ locations ] ]: the file bioformats2raw opens, then the files a companion .ome references
    def ch_images = ch_raw
        .map { meta, raw -> [ meta, imageFiles(raw.toString()) ] }
        .branch { _meta, files ->
            remote: files[0] ==~ /^(https?|ftp):\/\/.+/
            in_place: true
        }

    //
    // MODULE: copy each file of an http(s):// or ftp:// row (main.nf publishes it to <outdir>/raw/<dataset>/)
    //
    // One task per file; n_files lets each image go on to conversion as soon as its own files are copied
    ARIA2(
        ch_images.remote.flatMap { meta, files ->
            files.collect { location -> [ meta + [ n_files: files.size() ], location ] }
        }
    )
    // [ meta, file ]: the copied raw files, without the n_files key
    def ch_downloaded = ARIA2.out.downloaded_file
        .map { meta, downloaded -> [ meta.findAll { k, _v -> k != 'n_files' }, downloaded ] }
    def ch_copied = ARIA2.out.downloaded_file
        .map { meta, downloaded -> [ groupKey(meta.findAll { k, _v -> k != 'n_files' }, meta.n_files), downloaded ] }
        .groupTuple()
        .map { key, files -> [ key.getGroupTarget(), companionFirst(files) ] }

    // Local paths and s3:// URLs are used in place
    def ch_in_place = ch_images.in_place
        .map { meta, files -> [ meta, companionFirst(files.collect { location -> file(location, checkIfExists: true) }) ] }

    //
    // MODULE: convert each image to OME-Zarr (main.nf publishes it to <outdir>/zarr/<image_id>.ome.zarr)
    //
    BIOFORMATS2RAW(ch_copied.mix(ch_in_place))

    // [ meta, location ]: input of the analysis. This is the task's own output (its work directory), not the
    // published copy: publishing (the workflow output block) runs on separate transfer threads and Nextflow does
    // not order it before downstream tasks, so reading <outdir>/zarr could race with it (on an s3:// --outdir in particular).
    // The task output is complete when the value is emitted. bioformats2raw writes the image (series 0) to <zarr>/0.
    def ch_locations = BIOFORMATS2RAW.out.omezarr
        .map { meta, zarr ->
            def uri = zarr.toUriString()
            [ meta, (uri.startsWith('file:') ? zarr.toString() : uri) + '/0' ]
        }

    // [ meta, location ]: the published copy, written to <outdir>/samplesheet_zarr.csv for later runs
    def zarr_base = outdir ==~ /^[a-z][a-z0-9+.-]*:\/\/.+/
        ? outdir.toString().replaceAll('/+$', '')
        : file(outdir).toAbsolutePath().toString()
    def ch_published = BIOFORMATS2RAW.out.omezarr
        .map { meta, zarr -> [ meta, "${zarr_base}/zarr/${zarr.name}/0".toString() ] }

    emit:
    raw       = ch_downloaded              // channel: [ val(meta), path(raw file) ], copies of http(s)/ftp rows
    omezarr   = BIOFORMATS2RAW.out.omezarr // channel: [ val(meta), path(ome.zarr) ]
    locations = ch_locations               // channel: [ val(meta), val(zarr location) ], task output, input of the analysis
    published = ch_published               // channel: [ val(meta), val(zarr location) ], <outdir>/zarr/<id>.ome.zarr/0
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// Locations of the files of one image: the row's own file and, for a companion .ome, the files its
// TiffData/UUID elements name (same folder as the companion). The row value is used as given (a URL
// is already encoded); only the file names read from the companion XML are URL-encoded.
//
def imageFiles(String location) {
    if (!location.endsWith('.companion.ome')) {
        return [ location ]
    }
    def remote = location ==~ /^(https?|ftp):\/\/.+/
    def xml = file(location, checkIfExists: true).text
    def folder = location.substring(0, location.lastIndexOf('/') + 1)
    def referenced = (xml =~ /FileName="([^"]+)"/).collect { m ->
        "${folder}${remote ? encodeUrlPath(m[1]) : m[1]}".toString()
    }.unique()
    return [ location ] + referenced
}

//
// Percent-encode the characters of a relative path that are not valid in a URL path (e.g. '#')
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
