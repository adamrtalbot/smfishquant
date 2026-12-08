#!/usr/bin/env nextflow
/*
    Scratch downloader benchmark: nf-core WGET vs nf-core ARIA2 on the same URL list.
    Each configuration (an alias with its own ext.args in benchmark.config) starts only after the
    previous one has finished, so the configurations never compete for EBI.
*/
include { WGET  as WGET_FIRST    } from '../../../modules/nf-core/wget/main'
include { WGET  as WGET_LAST     } from '../../../modules/nf-core/wget/main'
include { ARIA2 as ARIA2_C1_NONE } from '../../../modules/nf-core/aria2/main'
include { ARIA2 as ARIA2_C2_NONE } from '../../../modules/nf-core/aria2/main'
include { ARIA2 as ARIA2_C4_NONE } from '../../../modules/nf-core/aria2/main'
include { ARIA2 as ARIA2_C1_PREALLOC } from '../../../modules/nf-core/aria2/main'
include { ARIA2 as ARIA2_C2_PREALLOC } from '../../../modules/nf-core/aria2/main'
include { ARIA2 as ARIA2_C4_PREALLOC } from '../../../modules/nf-core/aria2/main'

process CHECK {
    tag "${meta.config} ${meta.id}"
    container 'community.wave.seqera.io/library/wget:1.21.4--8b0fcde81c17be5e'
    cpus 1
    memory '1 GB'

    input:
    tuple val(meta), path(copy)

    output:
    stdout

    script:
    """
    printf '%s,%s,%s,%s,%s\\n' "${meta.config}" "${meta.id}" "${copy.name}" "\$(stat -L -c %s ${copy})" "\$(md5sum < ${copy} | cut -d' ' -f1)"
    """
}

workflow {
    // Default URL list: assets/samplesheet_test_full.csv (projectDir is the script folder or the repository root)
    def urls = params.bench_urls ?: [ "${projectDir}/../../../assets", "${projectDir}/assets" ]
        .collect { dir -> file("${dir}/samplesheet_test_full.csv") }
        .find { f -> f.exists() }
    log.info "projectDir: ${projectDir}; URL list: ${urls}"
    def ch_urls = channel.fromPath(urls)
        .splitCsv(header: true)
        .map { row -> [ [ id: row.image_id ], row.raw ] }

    def go = channel.value(1)

    // WGET first (or last), then ARIA2 with 1, 2 and 4 connections, without and with pre-allocation
    def wget_first_done = go
    if (params.bench_wget_first.toString() == "true") {
        WGET_FIRST(gate(ch_urls, go).map { meta, url -> [ meta + [ config: 'wget' ], url, suffix(url) ] })
        wget_first_done = done(WGET_FIRST.out.outfile)
    }
    ARIA2_C1_NONE(gate(ch_urls, wget_first_done).map { meta, url -> [ meta + [ config: 'aria2_c1_none' ], url ] })
    ARIA2_C2_NONE(gate(ch_urls, done(ARIA2_C1_NONE.out.downloaded_file)).map { meta, url -> [ meta + [ config: 'aria2_c2_none' ], url ] })
    ARIA2_C4_NONE(gate(ch_urls, done(ARIA2_C2_NONE.out.downloaded_file)).map { meta, url -> [ meta + [ config: 'aria2_c4_none' ], url ] })
    ARIA2_C1_PREALLOC(gate(ch_urls, done(ARIA2_C4_NONE.out.downloaded_file)).map { meta, url -> [ meta + [ config: 'aria2_c1_prealloc' ], url ] })
    ARIA2_C2_PREALLOC(gate(ch_urls, done(ARIA2_C1_PREALLOC.out.downloaded_file)).map { meta, url -> [ meta + [ config: 'aria2_c2_prealloc' ], url ] })
    ARIA2_C4_PREALLOC(gate(ch_urls, done(ARIA2_C2_PREALLOC.out.downloaded_file)).map { meta, url -> [ meta + [ config: 'aria2_c4_prealloc' ], url ] })
    def ch_copies = ARIA2_C1_NONE.out.downloaded_file
        .mix(ARIA2_C2_NONE.out.downloaded_file, ARIA2_C4_NONE.out.downloaded_file)
        .mix(ARIA2_C1_PREALLOC.out.downloaded_file, ARIA2_C2_PREALLOC.out.downloaded_file, ARIA2_C4_PREALLOC.out.downloaded_file)
    if (params.bench_wget_first.toString() == "true") {
        ch_copies = ch_copies.mix(WGET_FIRST.out.outfile)
    }
    else {
        WGET_LAST(gate(ch_urls, done(ARIA2_C4_PREALLOC.out.downloaded_file)).map { meta, url -> [ meta + [ config: 'wget' ], url, suffix(url) ] })
        ch_copies = ch_copies.mix(WGET_LAST.out.outfile)
    }

    // Size and md5 of every copy, after all downloads, so the checks never overlap a timed copy
    def all_done = done(ch_copies)
    CHECK(ch_copies.combine(all_done).map { meta, copy, _go -> [ meta, copy ] })
    CHECK.out
        .collectFile(name: 'checks.csv', storeDir: params.outdir, sort: true, seed: 'config,id,name,size,md5\n')
}

// [ meta, url ] items released once `previous` has a value
def gate(items, previous) {
    return items.combine(previous).map { meta, url, _go -> [ meta, url ] }
}

// One value once every item of `outputs` has arrived
def done(outputs) {
    return outputs.collect().map { _all -> 1 }
}

// Everything after the first '.' of the decoded file name (as workflows/convert_raw.nf)
def suffix(url) {
    def name = URLDecoder.decode(url.tokenize('/')[-1], 'UTF-8')
    return name.substring(name.indexOf('.') + 1)
}
