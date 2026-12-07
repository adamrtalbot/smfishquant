//
// Read one channel of an OME-Zarr as a single z-plane or the maximum projection over z,
// fetching only the metadata keys and the chunks of that plane
//

include { OMEZARR_READPLANE } from '../../../modules/local/omezarr/readplane/main'

workflow READ_OMEZARR_PLANE {

    take:
    ch_images     // channel: [ val(meta), val(zarr) ], zarr is a URL or absolute path string, never staged
    channel_label // string: channel label, e.g. 'TMR' (matches '5-TMR')
    z_index       // integer: 0-based z index, used when projection is 'none'
    t_index       // integer: 0-based time point; images without a t axis accept only 0
    projection    // string: 'none' or 'max'

    main:
    OMEZARR_READPLANE(ch_images, channel_label, z_index, t_index, projection)

    emit:
    plane = OMEZARR_READPLANE.out.tif // channel: [ val(meta), path(tif) ]: uint16 plane
    io    = OMEZARR_READPLANE.out.io  // channel: [ val(meta), path(io.json) ]: keys, chunks and bytes read
}
