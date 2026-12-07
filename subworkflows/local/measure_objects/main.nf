//
// Per-object features (label, mean intensity, area, perimeter, major axis length) from a label image
// and an intensity plane (Galaxy 2d_feature_extraction)
//

include { GALAXY_FEATUREEXTRACTION } from '../../../modules/local/galaxy/featureextraction/main'

workflow MEASURE_OBJECTS {

    take:
    ch_labels_planes // channel: [ val(meta), path(labels.tif), path(tif) ]: label image and the intensity plane

    main:
    GALAXY_FEATUREEXTRACTION(ch_labels_planes)

    emit:
    features = GALAXY_FEATUREEXTRACTION.out.features // channel: [ val(meta), path(features.tsv) ]
}
