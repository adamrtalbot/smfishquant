//
// Otsu threshold of a plane into a 0/255 mask (Galaxy 2d_auto_threshold); offset and bins come from task.ext in conf/modules.config
//

include { GALAXY_AUTOTHRESHOLD } from '../../../modules/local/galaxy/autothreshold/main'

workflow THRESHOLD_PLANE {

    take:
    ch_planes // channel: [ val(meta), path(tif) ]

    main:
    GALAXY_AUTOTHRESHOLD(ch_planes)

    emit:
    binary = GALAXY_AUTOTHRESHOLD.out.binary // channel: [ val(meta), path(tif) ]: 0/255 mask
}
