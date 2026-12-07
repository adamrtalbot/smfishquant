#!/usr/bin/env python3
"""Download one http(s):// or ftp:// URL over a single connection, with retry, resume and a size check.

Rendered by Nextflow (template directive) with URL, OUTPUT and ARGS. Python standard library only.

Each attempt writes to OUTPUT.part and resumes it (HTTP Range, FTP REST) when the server allows.
Transient failures (connection refused or reset, connect or stall timeout, DNS failure, HTTP 408,
421, 425, 429 and 5xx, FTP 4xx replies) are retried with exponential backoff plus random jitter,
up to --attempts. Permanent failures (other HTTP 4xx such as 403 and 404, FTP 5xx replies, a body
shorter or longer than Content-Length after the server ended the transfer) stop at once.

Exit codes: 0 downloaded; 75 transient failure on every attempt (EX_TEMPFAIL, worth retrying the
task later); 66 permanent failure (EX_NOINPUT, retrying cannot help); 64 bad arguments or URL.
"""

import argparse
import ftplib
import http.client
import os
import platform
import random
import shlex
import socket
import ssl
import sys
import time
import urllib.parse

URL = "${url}"
OUTPUT = "${output}"
ARGS = shlex.split("${task.ext.args ?: ''}")
TASK_PROCESS = "${task.process}"

EXIT_TRANSIENT = 75
EXIT_PERMANENT = 66
EXIT_USAGE = 64
CHUNK = 1 << 20
MAX_REDIRECTS = 5
RETRY_HTTP = {408, 421, 425, 429}


class Transient(Exception):
    """A failure that another attempt may fix."""


class Permanent(Exception):
    """A failure that another attempt cannot fix."""


def log(msg):
    sys.stderr.write(f"[download] {msg}\\n")
    sys.stderr.flush()


def parse_args(argv):
    p = argparse.ArgumentParser(prog="download", add_help=False)
    p.add_argument("--attempts", type=int, default=3, help="attempts in this task, including the first")
    p.add_argument("--backoff", type=float, default=10.0, help="base pause in s: base * 2^(n-1) + uniform(0, base)")
    p.add_argument("--max-backoff", type=float, default=300.0, help="cap on one pause in s")
    p.add_argument("--connect-timeout", type=float, default=30.0, help="TCP (and TLS) connect timeout in s")
    p.add_argument("--stall-timeout", type=float, default=60.0, help="fail an attempt after this many s without a byte")
    try:
        a = p.parse_args(argv)
    except SystemExit:
        log(f"ERROR: bad ext.args {argv!r}")
        sys.exit(EXIT_USAGE)
    if a.attempts < 1 or a.backoff < 0 or a.connect_timeout <= 0 or a.stall_timeout <= 0:
        log(f"ERROR: bad ext.args {argv!r}: attempts must be >= 1, timeouts > 0, backoff >= 0")
        sys.exit(EXIT_USAGE)
    return a


def part_size(part):
    return os.path.getsize(part) if os.path.exists(part) else 0


def net_error(stage, peer, exc):
    """Classify a socket-level exception raised while talking to the server."""
    where = f"{stage} {peer}" if peer else stage
    if isinstance(exc, ssl.SSLCertVerificationError):
        return Permanent(f"{where}: TLS certificate verification failed: {exc}")
    if isinstance(exc, (socket.timeout, TimeoutError)):
        return Transient(f"{where}: timed out ({'no connection' if stage == 'connect' else 'no data'})")
    if isinstance(exc, socket.gaierror):
        return Transient(f"{where}: DNS lookup failed: {exc}")
    if isinstance(exc, http.client.RemoteDisconnected):
        return Transient(f"{where}: server closed the connection without a response")
    if isinstance(exc, (OSError, http.client.HTTPException, EOFError, ftplib.error_reply)):
        return Transient(f"{where}: {type(exc).__name__}: {exc}")
    return None


def write_body(read, part, offset, expected_total, stage_peer):
    """Append chunks from read(n) to part from offset; return the final size. Read errors are transient."""
    mode = "ab" if offset else "wb"
    size = offset
    with open(part, mode) as fh:
        if offset:
            fh.truncate(offset)
        while True:
            try:
                buf = read(CHUNK)
            except Exception as exc:  # noqa: BLE001 - classified below
                err = net_error("read", stage_peer, exc)
                if err is None:
                    raise
                raise Transient(f"{err} after {size} bytes") from exc
            if not buf:
                break
            fh.write(buf)
            size += len(buf)
    if expected_total is not None and size != expected_total:
        raise Permanent(
            f"size mismatch: the server ended the transfer at {size} bytes, Content-Length says {expected_total}"
        )
    return size


def http_attempt(url, part, args):
    """One HTTP(S) attempt: follow redirects, resume from part, verify the size."""
    for _ in range(MAX_REDIRECTS + 1):
        u = urllib.parse.urlsplit(url)
        https = u.scheme == "https"
        port = u.port or (443 if https else 80)
        cls = http.client.HTTPSConnection if https else http.client.HTTPConnection
        conn = cls(u.hostname, port, timeout=args.connect_timeout)
        peer = f"{u.hostname}:{port}"
        try:
            try:
                conn.connect()
                ip, rport = conn.sock.getpeername()[:2]
                peer = f"{u.hostname} ({ip}):{rport}"
                conn.sock.settimeout(args.stall_timeout)
            except Exception as exc:  # noqa: BLE001
                err = net_error("connect", peer, exc)
                if err is None:
                    raise
                raise err from exc
            offset = part_size(part)
            path = u.path or "/"
            if u.query:
                path += "?" + u.query
            headers = {"User-Agent": f"smfishquant-download python/{platform.python_version()}", "Accept-Encoding": "identity"}
            if offset:
                headers["Range"] = f"bytes={offset}-"
            log(f"GET {url} from {peer}" + (f", resuming at byte {offset}" if offset else ""))
            try:
                conn.request("GET", path, headers=headers)
                resp = conn.getresponse()
            except Exception as exc:  # noqa: BLE001
                err = net_error("response", peer, exc)
                if err is None:
                    raise
                raise err from exc
            status = resp.status
            if status in (301, 302, 303, 307, 308):
                location = resp.getheader("Location")
                if not location:
                    raise Permanent(f"HTTP {status} {resp.reason} without a Location header")
                url = urllib.parse.urljoin(url, location)
                log(f"HTTP {status}: redirected to {url}")
                continue
            if status == 416 and offset:
                total = (resp.getheader("Content-Range") or "").rpartition("/")[2]
                if total.isdigit() and int(total) == offset:
                    return offset
                os.remove(part)
                raise Transient(f"HTTP 416 for a resume at byte {offset} (server size {total or 'unknown'}); restarting from 0")
            if status in RETRY_HTTP or 500 <= status <= 599:
                raise Transient(f"HTTP {status} {resp.reason}")
            if status not in (200, 206):
                raise Permanent(f"HTTP {status} {resp.reason}")
            length = resp.getheader("Content-Length")
            length = int(length) if length and length.isdigit() else None
            if status == 206:
                start, _, total = (resp.getheader("Content-Range") or "").removeprefix("bytes ").partition("/")
                start = start.partition("-")[0]
                if not start.isdigit() or int(start) != offset:
                    raise Transient(f"HTTP 206 with Content-Range '{resp.getheader('Content-Range')}' for a resume at byte {offset}")
                expected = int(total) if total.isdigit() else (offset + length if length is not None else None)
            else:
                if offset:
                    log(f"server ignored the Range request (HTTP 200): restarting from byte 0")
                offset = 0
                expected = length
            if expected is None:
                log("no Content-Length: the size cannot be verified")
            return write_body(resp.read1, part, offset, expected, peer)
        finally:
            conn.close()
    raise Permanent(f"more than {MAX_REDIRECTS} redirects")


def ftp_attempt(url, part, args):
    """One FTP attempt (passive, binary): resume with REST, verify against SIZE."""
    u = urllib.parse.urlsplit(url)
    port = u.port or 21
    peer = f"{u.hostname}:{port}"
    ftp = ftplib.FTP(timeout=args.connect_timeout)
    try:
        try:
            ftp.connect(u.hostname, port)
            ip, rport = ftp.sock.getpeername()[:2]
            peer = f"{u.hostname} ({ip}):{rport}"
            ftp.sock.settimeout(args.stall_timeout)
            ftp.timeout = args.stall_timeout  # data connections
            ftp.login(urllib.parse.unquote(u.username or "anonymous"), urllib.parse.unquote(u.password or "anonymous@"))
            ftp.voidcmd("TYPE I")
            path = urllib.parse.unquote(u.path)
            try:
                expected = ftp.size(path)
            except ftplib.error_perm:
                expected = None
            offset = part_size(part)
            log(f"RETR {url} from {peer}" + (f", resuming at byte {offset}" if offset else ""))
            conn, _ = ftp.ntransfercmd(f"RETR {path}", offset or None)
        except ftplib.error_temp as exc:
            raise Transient(f"FTP {peer}: {exc}") from exc
        except ftplib.error_perm as exc:
            raise Permanent(f"FTP {peer}: {exc}") from exc
        except Permanent:
            raise
        except Exception as exc:  # noqa: BLE001
            err = net_error("connect", peer, exc)
            if err is None:
                raise
            raise err from exc
        if expected is None:
            log("no SIZE reply: the size cannot be verified")
        with conn:
            size = write_body(conn.recv, part, offset, expected, peer)
        try:
            ftp.voidresp()
        except ftplib.error_temp as exc:
            raise Transient(f"FTP {peer}: transfer ended with {exc}") from exc
        except (ftplib.error_perm, ftplib.error_reply) as exc:
            raise Permanent(f"FTP {peer}: transfer ended with {exc}") from exc
        except Exception:  # noqa: BLE001 - the data already matched SIZE (or SIZE is unknown)
            pass
        return size
    finally:
        try:
            ftp.close()
        except Exception:  # noqa: BLE001
            pass


def main():
    args = parse_args(ARGS)
    scheme = urllib.parse.urlsplit(URL).scheme.lower()
    if scheme not in ("http", "https", "ftp") or not urllib.parse.urlsplit(URL).hostname:
        log(f"ERROR: unsupported URL '{URL}': expected http://, https:// or ftp://")
        sys.exit(EXIT_USAGE)
    if not OUTPUT or "/" in OUTPUT or OUTPUT in (".", ".."):
        log(f"ERROR: cannot name a file after the last path segment of '{URL}'")
        sys.exit(EXIT_USAGE)
    attempt_fn = ftp_attempt if scheme == "ftp" else http_attempt
    part = OUTPUT + ".part"
    errors = []
    started = time.monotonic()
    for attempt in range(1, args.attempts + 1):
        log(f"attempt {attempt}/{args.attempts}")
        try:
            size = attempt_fn(URL, part, args)
        except Permanent as exc:
            log(f"attempt {attempt}/{args.attempts} failed (permanent): {exc}")
            log(f"DOWNLOAD FAILED (permanent, not retried): {URL}: {exc}")
            sys.exit(EXIT_PERMANENT)
        except Transient as exc:
            errors.append(str(exc))
            log(f"attempt {attempt}/{args.attempts} failed (transient): {exc}")
            if attempt < args.attempts:
                pause = min(args.max_backoff, args.backoff * 2 ** (attempt - 1) + random.uniform(0, args.backoff))
                log(f"retrying in {pause:.1f} s")
                time.sleep(pause)
            continue
        os.replace(part, OUTPUT)
        seconds = time.monotonic() - started
        retries = attempt - 1
        summary = (
            f"DOWNLOAD OK: {URL} -> {OUTPUT}: {size} bytes in {seconds:.1f} s, "
            f"attempts={attempt} retries={retries}"
        )
        if errors:
            summary += " (retried after: " + "; ".join(errors) + ")"
        log(summary)
        print(summary)
        return
    log(
        f"DOWNLOAD FAILED (transient, gave up after {args.attempts} attempts): {URL}: last error: {errors[-1]}"
    )
    sys.exit(EXIT_TRANSIENT)


with open("versions.yml", "w") as fh:
    fh.write(f'"{TASK_PROCESS}":\\n    python: {platform.python_version()}\\n')

main()
