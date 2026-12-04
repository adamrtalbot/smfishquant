//
// Label image from a spot table (Galaxy points2labelimage), as TIFF and OME-Zarr
//

include { GALAXY_POINTS2LABELIMAGE } from '../../../modules/local/galaxy/points2labelimage/main'

workflow RASTERIZE_SPOTS {

    take:
    ch_spots_planes // channel: [ val(meta), path(tsv), path(tif) ]: spot table and the plane that gives the shape

    main:
    GALAXY_POINTS2LABELIMAGE(ch_spots_planes)

    emit:
    labels_tif  = GALAXY_POINTS2LABELIMAGE.out.tif  // channel: [ val(meta), path(labels.tif) ]
    labels_zarr = GALAXY_POINTS2LABELIMAGE.out.zarr // channel: [ val(meta), path(labels.ome.zarr) ]
}
