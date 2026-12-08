//
// Connected-component label image from a binary mask (Galaxy binary2labelimage), as TIFF and OME-Zarr;
// connectivity and minimum object size come from task.ext in conf/modules.config
//

include { GALAXY_BINARY2LABELIMAGE } from '../../../modules/local/galaxy/binary2labelimage/main'

workflow LABEL_OBJECTS {

    take:
    ch_masks // channel: [ val(meta), path(tif) ]: binary masks

    main:
    GALAXY_BINARY2LABELIMAGE(ch_masks)

    emit:
    labels_tif  = GALAXY_BINARY2LABELIMAGE.out.labels_tif  // channel: [ val(meta), path(labels.tif) ]
    labels_zarr = GALAXY_BINARY2LABELIMAGE.out.labels_zarr // channel: [ val(meta), path(labels.ome.zarr) ]
}
