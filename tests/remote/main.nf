#!/usr/bin/env nextflow
/*
 * Remote check for OMEZARR_READPLANE (not part of the pipeline, excluded from CI).
 * Reads one plane from a remote OME-Zarr, crops it at the fixture's recorded offset and compares the
 * crop with the committed fixture's plane. The repository's conf/modules.config publishes <id>.tif and
 * <id>.io.json to <outdir>/omezarr/ and remote_check.json to <outdir>/remote/.
 *
 *   nextflow run tests/remote/main.nf -profile docker --outdir results_remote
 */

include { OMEZARR_READPLANE } from '../../modules/local/omezarr/readplane/main'

params.zarr_url = 'https://livingobjects.ebi.ac.uk/idr/zarr/v0.4/idr0047A/4496763.zarr'
params.channel = 'TMR'
params.z = 10
params.fixture = "${projectDir}/../data/fixture.ome.zarr"
// sum of object sizes under the public 4496763.zarr (all levels), `aws s3 ls --recursive --summarize`
params.total_stored_bytes = 739547806
params.outdir = 'results_remote'

process REMOTE_COMPARE {
    tag "${meta.id}"
    container 'community.wave.seqera.io/library/aiohttp_fsspec_gcsfs_numcodecs_pruned:ede543503deca061'

    input:
    tuple val(meta), path(plane), path(io)
    path fixture
    val z
    val total_stored_bytes

    output:
    path 'remote_check.json'

    script:
    """
    #!/usr/bin/env python3
    import json, numpy as np, tifffile, zarr
    grp = zarr.open_group('${fixture}', mode='r')
    attrs = grp.attrs.asdict()
    y0, x0 = attrs['smfishquant_fixture']['crop_yx_offset']
    labels = [c['label'] for c in attrs['omero']['channels']]
    ref = grp['0'][labels.index('5-TMR'), ${z}]
    plane = tifffile.imread('${plane}')
    crop = plane[y0:y0 + ref.shape[0], x0:x0 + ref.shape[1]]
    io = json.load(open('${io}'))
    out = {
        'source_url': io['source_url'], 'channel_label': io['channel_label'], 'z': io['z'],
        'crop_yx_offset': [y0, x0], 'plane_shape': list(plane.shape), 'plane_dtype': str(plane.dtype),
        'pixel_equal': bool(crop.dtype == ref.dtype and np.array_equal(crop, ref)),
        'n_pixels_compared': int(ref.size), 'n_pixels_different': int((crop != ref).sum()),
        'chunk_keys': io['chunk_keys'], 'bytes_read': io['bytes_read'],
        'total_stored_bytes': ${total_stored_bytes},
        'bytes_read_fraction': io['bytes_read'] / ${total_stored_bytes},
    }
    out['bytes_read_below_2pct'] = out['bytes_read_fraction'] < 0.02
    json.dump(out, open('remote_check.json', 'w'), indent=2)
    """
}

workflow {
    OMEZARR_READPLANE(
        channel.of([[id: 'remote_4496763_TMR_z10'], params.zarr_url]),
        params.channel,
        params.z,
        0,
        'none',
    )
    REMOTE_COMPARE(
        OMEZARR_READPLANE.out.tif.join(OMEZARR_READPLANE.out.io),
        file(params.fixture, checkIfExists: true),
        params.z,
        params.total_stored_bytes,
    )
}
