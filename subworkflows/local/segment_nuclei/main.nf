//
// Per-image nuclei segmentation, as the steps before the OMERO upload in WorkflowHub 1259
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
    ch_images     // channel: [ val(meta), val(zarr) ], zarr is a URL or absolute path string, never staged
    channel_label // string: channel label of the nuclei stain, e.g. 'Channel 0' (bioformats2raw's name for a single-channel image)
    z_index       // integer: 0-based z index of the plane to segment
    t_index       // integer: 0-based time point; images without a t axis accept only 0

    main:

    //
    // Record where each plane comes from in its meta; the label OME-Zarr stores these keys as its link to the source
    //
    def ch_sources = ch_images.map { meta, zarr ->
        [ meta + [source_url: zarr, image_id: meta.id, channel: channel_label, z: z_index, t: t_index], zarr ]
    }

    //
    // Read the selected plane (a single z-plane, no projection): only the metadata keys and the plane's chunks are fetched
    //
    READ_OMEZARR_PLANE(ch_sources, channel_label, z_index, t_index, 'none')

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
