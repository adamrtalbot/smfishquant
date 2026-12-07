// Download one http(s):// or ftp:// URL inside a task, as one stream over a single connection.
//
// Why a task and not Nextflow's own http/ftp staging: the copy then gets its own CPU, memory, disk
// and network (it runs on a worker, not in the head job or the task launch path), and the module
// controls the retry, the timeouts, the resume and the size check, and reports which one failed.
//
// Why this method (see meta.yml): on the BioFAIR CE every aria2 attempt to http://ftp.ebi.ac.uk
// stalled at 0 bytes for 10 x 60 s before failing (blackholed port 80), with no readable message.
// The diagnosis recommends https, one connection per file, a ~30 s connect and ~60 s stall
// timeout, 2-3 attempts, and a log of the resolved address and the stage that failed. The script
// is Python standard library only. nf-core/modules wget (WGET) was not used: it writes `-O -` to
// stdout, so it cannot resume a .part file; wget 1.21.4 retries a body shorter than Content-Length
// and exits 4 for it, the same code as a transient give-up, so a size mismatch cannot be permanent;
// and --waitretry is a linear wait with no jitter. curl --retry does not retry HTTP 421, and
// --retry-all-errors also retries 403/404.
//
// Exit codes: 75 = transient failure on every attempt (worth a task retry), 66 = permanent
// (403/404, size mismatch, FTP 5xx; do not retry), 64 = bad URL or ext.args.
process DOWNLOAD {
    tag "${meta.id}"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container 'community.wave.seqera.io/library/python_procps-ng:800b00fc94ce5dfc'

    input:
    tuple val(meta), val(url)

    output:
    tuple val(meta), path("${output}"), emit: downloaded_file
    path "versions.yml", topic: versions, emit: versions

    script:
    // file name = last path segment of the URL, percent-decoded (as aria2 names it): .../%231_Raw/a%5Fb.tif -> a_b.tif
    output = new URI(url.toString()).getPath().tokenize('/').with { segments -> segments ? segments.last() : '' }
    // ext.args: --attempts 3 --backoff 10 --max-backoff 300 --connect-timeout 30 --stall-timeout 60 (defaults)
    template('download.py')

    stub:
    output = new URI(url.toString()).getPath().tokenize('/').with { segments -> segments ? segments.last() : '' }
    """
    touch '${output}'
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: stub
    END_VERSIONS
    """
}
