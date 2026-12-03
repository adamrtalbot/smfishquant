//
// Contrast-limited adaptive histogram equalisation (Galaxy 2d_histogram_equalization, CLAHE)
//

include { GALAXY_HISTOGRAMEQUALIZATION } from '../../../modules/local/galaxy/histogramequalization/main'

workflow EQUALIZE_PLANE_HISTOGRAM {

    take:
    ch_planes // channel: [ val(meta), path(tif) ]

    main:
    GALAXY_HISTOGRAMEQUALIZATION(ch_planes)

    emit:
    clahe = GALAXY_HISTOGRAMEQUALIZATION.out.tif // channel: [ val(meta), path(tif) ]
}
