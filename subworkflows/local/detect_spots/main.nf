//
// Per-image 2D spot detection, as in the GTN '2D spot detection' workflow:
// read one plane from the OME-Zarr -> CLAHE -> LoG spot detection -> label image -> contour overlay
//

include { READ_OMEZARR_PLANE       } from '../read_omezarr_plane'
include { EQUALIZE_PLANE_HISTOGRAM } from '../equalize_plane_histogram'
include { FIND_SPOTS               } from '../find_spots'
include { RASTERIZE_SPOTS          } from '../rasterize_spots'
include { DRAW_SPOT_OVERLAY        } from '../draw_spot_overlay'

workflow DETECT_SPOTS {

    take:
    ch_images      // channel: [ val(meta), val(zarr) ], zarr is a URL or absolute path string, never staged
    channel_label  // string: channel label, e.g. 'TMR' (matches '5-TMR')
    z_index        // integer: 0-based z index, used when projection is 'none'
    t_index        // integer: 0-based time point; images without a t axis accept only 0
    projection     // string: 'none' (single z-plane) or 'max' (maximum projection over z)

    main:

    //
    // Record where each plane comes from in its meta; the label OME-Zarr stores these keys as its link to the source
    //
    def ch_planes = ch_images.map { meta, zarr ->
        [
            meta + [source_url: zarr, image_id: meta.id, channel: channel_label, z: projection == 'max' ? 'max' : z_index, t: t_index],
            zarr, channel_label, projection == 'max' ? null : z_index, t_index, projection
        ]
    }

    //
    // Read the selected plane: only the metadata keys and the plane's chunks are fetched
    //
    READ_OMEZARR_PLANE(ch_planes)

    //
    // Contrast-limited adaptive histogram equalisation (Galaxy 2d_histogram_equalization)
    //
    EQUALIZE_PLANE_HISTOGRAM(READ_OMEZARR_PLANE.out.plane)

    //
    // LoG spot detection on the CLAHE plane (Galaxy spot_detection_2d)
    //
    FIND_SPOTS(EQUALIZE_PLANE_HISTOGRAM.out.clahe)

    //
    // Label image from the spot table; the raw plane gives the shape. A plane without spots has a TSV
    // with no rows (no header either), which Galaxy points2labelimage rejects, so such a plane gets
    // no label image and no overlay, as in Galaxy. Its spot table is still emitted.
    //
    def ch_spots_found = FIND_SPOTS.out.spots.filter { _meta, spots -> spots.countLines() > 1 }
    RASTERIZE_SPOTS(
        ch_spots_found.join(READ_OMEZARR_PLANE.out.plane, by: 0, failOnDuplicate: true)
    )

    //
    // Red spot contours on the CLAHE plane (Galaxy overlay_images)
    //
    DRAW_SPOT_OVERLAY(
        EQUALIZE_PLANE_HISTOGRAM.out.clahe.join(RASTERIZE_SPOTS.out.labels_tif, by: 0, failOnDuplicate: true)
    )

    emit:
    io          = READ_OMEZARR_PLANE.out.io           // channel: [ val(meta), path(io.json) ]: keys, chunks and bytes read
    plane       = READ_OMEZARR_PLANE.out.plane        // channel: [ val(meta), path(tif) ]: raw uint16 plane
    clahe       = EQUALIZE_PLANE_HISTOGRAM.out.clahe  // channel: [ val(meta), path(tif) ]: CLAHE plane
    spots       = FIND_SPOTS.out.spots                // channel: [ val(meta), path(tsv) ]: spot table
    labels_tif  = RASTERIZE_SPOTS.out.labels_tif      // channel: [ val(meta), path(labels.tif) ]: planes with at least one spot
    labels_zarr = RASTERIZE_SPOTS.out.labels_zarr     // channel: [ val(meta), path(labels.ome.zarr) ]: planes with at least one spot
    overlay     = DRAW_SPOT_OVERLAY.out.overlay       // channel: [ val(meta), path(png) ]: planes with at least one spot
}
