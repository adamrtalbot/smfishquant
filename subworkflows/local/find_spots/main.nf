//
// LoG spot detection (Galaxy spot_detection_2d); detection settings come from task.ext in conf/modules.config
//

include { GALAXY_SPOTDETECTION2D } from '../../../modules/local/galaxy/spotdetection2d/main'

workflow FIND_SPOTS {

    take:
    ch_planes // channel: [ val(meta), path(tif) ]: CLAHE planes

    main:
    GALAXY_SPOTDETECTION2D(ch_planes)

    emit:
    spots = GALAXY_SPOTDETECTION2D.out.tsv // channel: [ val(meta), path(tsv) ]
}
