//
// Read one channel of an OME-Zarr as a single z-plane or the maximum projection over z,
// fetching only the metadata keys and the chunks of that plane
//

include { OMEZARR_READPLANE } from '../../../modules/local/omezarr/readplane/main'

workflow READ_OMEZARR_PLANE {

    take:
    ch_planes // channel: [ val(meta), val(zarr), val(channel), val(z), val(t), val(projection) ], one plane per item;
              // zarr is a URL or absolute path string, never staged; channel a label, e.g. 'TMR' (matches '5-TMR');
              // z the 0-based z index (null for projection 'max'); t the 0-based time point (images without a
              // t axis accept only 0); projection 'none' or 'max'

    main:
    OMEZARR_READPLANE(ch_planes)

    emit:
    plane = OMEZARR_READPLANE.out.tif // channel: [ val(meta), path(tif) ]: uint16 plane
    io    = OMEZARR_READPLANE.out.io  // channel: [ val(meta), path(io.json) ]: keys, chunks and bytes read
}
