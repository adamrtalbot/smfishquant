//
// Gaussian smoothing of a plane (Galaxy 2d_simple_filter); sigma comes from task.ext in conf/modules.config
//

include { GALAXY_FILTERIMAGE } from '../../../modules/local/galaxy/filterimage/main'

workflow SMOOTH_PLANE {

    take:
    ch_planes // channel: [ val(meta), path(tif) ]

    main:
    GALAXY_FILTERIMAGE(ch_planes)

    emit:
    smoothed = GALAXY_FILTERIMAGE.out.filtered // channel: [ val(meta), path(tif) ]
}
