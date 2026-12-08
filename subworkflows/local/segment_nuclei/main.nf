//
// Per-plane nuclei segmentation, as the steps before the OMERO upload in WorkflowHub 1259
// ('Nuclei counting w/ OMERO upload'): read one plane from the OME-Zarr -> CLAHE -> Gaussian
// -> Otsu threshold -> connected-component labels -> per-object features on the raw plane
//

include { READ_OMEZARR_PLANE       } from '../read_omezarr_plane'
include { EQUALIZE_PLANE_HISTOGRAM } from '../equalize_plane_histogram'
include { SMOOTH_PLANE             } from '../smooth_plane'
include { THRESHOLD_PLANE          } from '../threshold_plane'
include { LABEL_OBJECTS            } from '../label_objects'
include { MEASURE_OBJECTS          } from '../measure_objects'

workflow SEGMENT_NUCLEI {

    take:
    ch_planes // channel: [ val(meta), val(zarr), val(channel), val(z), val(t), val(projection) ], one plane per item;
              // zarr is a URL or absolute path string, never staged; channel the nuclei stain's label, e.g. 'Channel 0'
              // (bioformats2raw's name for a single-channel image); z the 0-based z index; t 0; projection 'none'.
              // meta.id is unique per plane; meta.source_url, image_id, channel, z and t are the label OME-Zarr's
              // link to the source

    main:

    //
    // Read the selected plane (a single z-plane, no projection): only the metadata keys and the plane's chunks are fetched
    //
    READ_OMEZARR_PLANE(ch_planes)

    //
    // Contrast-limited adaptive histogram equalisation (Galaxy 2d_histogram_equalization)
    //
    EQUALIZE_PLANE_HISTOGRAM(READ_OMEZARR_PLANE.out.plane)

    //
    // Gaussian smoothing of the CLAHE plane (Galaxy 2d_simple_filter)
    //
    SMOOTH_PLANE(EQUALIZE_PLANE_HISTOGRAM.out.clahe)

    //
    // Otsu threshold of the smoothed plane (Galaxy 2d_auto_threshold)
    //
    THRESHOLD_PLANE(SMOOTH_PLANE.out.smoothed)

    //
    // Connected components of the mask (Galaxy binary2labelimage, mode cca)
    //
    LABEL_OBJECTS(THRESHOLD_PLANE.out.binary)

    //
    // Features of each object, with the raw plane (not the CLAHE or smoothed one) as the intensity image, as in WorkflowHub 1259
    //
    MEASURE_OBJECTS(
        LABEL_OBJECTS.out.labels_tif.join(READ_OMEZARR_PLANE.out.plane, by: 0, failOnDuplicate: true, failOnMismatch: true)
    )

    emit:
    io          = READ_OMEZARR_PLANE.out.io        // channel: [ val(meta), path(io.json) ]: keys, chunks and bytes read
    plane       = READ_OMEZARR_PLANE.out.plane     // channel: [ val(meta), path(tif) ]: raw plane
    labels_tif  = LABEL_OBJECTS.out.labels_tif     // channel: [ val(meta), path(labels.tif) ]
    labels_zarr = LABEL_OBJECTS.out.labels_zarr    // channel: [ val(meta), path(labels.ome.zarr) ]
    features    = MEASURE_OBJECTS.out.features     // channel: [ val(meta), path(features.tsv) ]
}
