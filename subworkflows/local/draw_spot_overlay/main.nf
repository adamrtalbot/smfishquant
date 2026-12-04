//
// Red spot contours on the CLAHE plane (Galaxy overlay_images)
//

include { GALAXY_OVERLAYIMAGES } from '../../../modules/local/galaxy/overlayimages/main'

workflow DRAW_SPOT_OVERLAY {

    take:
    ch_planes_labels // channel: [ val(meta), path(tif), path(labels.tif) ]: CLAHE plane and label image

    main:
    GALAXY_OVERLAYIMAGES(ch_planes_labels)

    emit:
    overlay = GALAXY_OVERLAYIMAGES.out.png // channel: [ val(meta), path(png) ]
}
