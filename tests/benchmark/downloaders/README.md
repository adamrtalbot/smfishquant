# Downloader benchmark: nf-core WGET vs nf-core ARIA2 (scratch)

Scratch benchmark for the ticket "Benchmark nf-core WGET against nf-core ARIA2 for EBI raw-image copies".
Not part of the pipeline or of nf-test. It is removed before review.

## Decision threshold (written before any result was seen)

ARIA2 replaces WGET only if one of these holds; otherwise WGET stays, because it is the simpler tool
(one connection per file, the decoded-name contract already works, already proven on all 337 files):

1. Speed: for at least one ARIA2 configuration, over >= 3 repeats on the 2-file set (6 file copies),
   - the median per-file task realtime is >= 20% lower than WGET's median, and
   - the per-repeat median ranges (min-max) of the two tools do not overlap, and
   - it has no more failed task attempts (Nextflow retries or failures) than WGET.
2. Reliability: in the local fault tests ARIA2 is strictly better on a fault that matters for EBI
   (a stall fails within ~2x the configured timeout where WGET does not, or a partial transfer resumes
   where WGET restarts from byte 0), and it is not worse on any other fault (refused connection, reset,
   503, 421 retried; 404 fails without retry; short body detected, not accepted).

A configuration that wins only with pre-allocation is reported with its extra write bytes.

## Run

    tw launch smfishquant -w 162690105070735 -c smfishquant-london-fusion -r <branch> --commit-id <sha> \
        --main-script tests/benchmark/downloaders/main.nf --config tests/benchmark/downloaders/benchmark.config \
        --params-file p.yml --nextflow-version 26.04.0 -n <name>

with `outdir` (unique) and `bench_wget_first` (true/false, rotates WGET to the start or end of the chain) in p.yml.
The configurations run one after another (each waits for the previous one), with maxForks 6 and no task cache.
