#!/usr/bin/env python3
"""Regression test harness for simplepg (design/07 section 5.2).

Starts a fresh simplepg server on an ephemeral port with a temporary data
directory, runs each test/sql/*.sql file statement by statement over the
frontend/backend wire protocol (pure-Python client, simple query protocol),
formats results in a stable psql-like text form, and diffs against
test/expected/*.out.

Output format per statement:
    <statement as written, whitespace-collapsed>;
    col1 | col2          (only when the statement returns rows)
    val1 | val2          (NULL printed as NULL)
    (N rows)
    <CommandComplete tag>
  or, on error:
    ERROR: <sqlstate>: <message>
    DETAIL: ...          (when present)
    HINT: ...            (when present)
  Notices are printed as "NOTICE: <message>" before the result.

Expected outputs are generated with --update-expected and MUST be reviewed
against PostgreSQL behavior before committing (design/07 section 5.2): a
diff is a bug or a documented deviation, never silently accepted. Known
deviations are marked with "-- DEVIATION:" comments in the .sql files.

COPY is intentionally not covered here: it needs CopyIn/CopyOut streaming
in the client, which this minimal harness does not implement. COPY is
exercised by pgbench -i acceptance instead (design/07 section 5.3).

Usage:
    python3 test/scripts/run_regression.py [--update-expected]
        [--binary PATH] [--keep] [test-name ...]
"""

import argparse
import difflib
import os
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SQL_DIR = os.path.join(ROOT, "test", "sql")
EXPECTED_DIR = os.path.join(ROOT, "test", "expected")
DEFAULT_BINARY = os.path.join(ROOT, "zig-out", "bin", "simplepg")


# --------------------------------------------------------------------------
# Minimal wire-protocol client (simple query protocol only)
# --------------------------------------------------------------------------

class PgError(Exception):
    pass


class Connection:
    def __init__(self, host, port, user="postgres", database="postgres"):
        self.sock = socket.create_connection((host, port), timeout=30)
        self.buf = b""
        params = b"user\x00" + user.encode() + b"\x00database\x00" + \
            database.encode() + b"\x00\x00"
        # StartupMessage: length, protocol 3.0, params
        self.sock.sendall(struct.pack("!II", len(params) + 8, 196608) + params)
        self.params = {}
        while True:
            typ, payload = self._read_msg()
            if typ == b"R":      # AuthenticationOk (trust)
                pass
            elif typ == b"S":    # ParameterStatus
                k, v = payload.split(b"\x00", 2)[:2]
                self.params[k.decode()] = v.decode()
            elif typ == b"K":    # BackendKeyData
                pass
            elif typ == b"E":
                raise PgError("startup error: " + self._err_text(payload))
            elif typ == b"Z":    # ReadyForQuery
                break

    def _read_exact(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise PgError("connection closed by server")
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def _read_msg(self):
        typ = self._read_exact(1)
        (length,) = struct.unpack("!I", self._read_exact(4))
        return typ, self._read_exact(length - 4)

    @staticmethod
    def _err_fields(payload):
        fields = {}
        for part in payload.split(b"\x00"):
            if len(part) >= 2:
                fields[chr(part[0])] = part[1:].decode("utf-8", "replace")
        return fields

    def _err_text(self, payload):
        f = self._err_fields(payload)
        return f.get("C", "?????") + ": " + f.get("M", "")

    def query(self, sql):
        """Run one simple-query string; return list of result dicts.

        Each result: {columns, rows, tag, error, notices}. A simple query
        string normally holds one statement here, but the server may return
        several result sets; all are collected until ReadyForQuery.
        """
        body = sql.encode() + b"\x00"
        self.sock.sendall(b"Q" + struct.pack("!I", len(body) + 4) + body)
        results = []
        cur = None
        while True:
            typ, payload = self._read_msg()
            if typ == b"T":      # RowDescription
                (nfields,) = struct.unpack("!H", payload[:2])
                cols, off = [], 2
                for _ in range(nfields):
                    end = payload.index(b"\x00", off)
                    cols.append(payload[off:end].decode())
                    off = end + 1 + 18
                cur = {"columns": cols, "rows": [], "tag": None,
                       "error": None, "notices": []}
                results.append(cur)
            elif typ == b"D":    # DataRow
                (nfields,) = struct.unpack("!H", payload[:2])
                vals, off = [], 2
                for _ in range(nfields):
                    (vlen,) = struct.unpack("!i", payload[off:off + 4])
                    off += 4
                    if vlen < 0:
                        vals.append(None)
                    else:
                        vals.append(payload[off:off + vlen].decode(
                            "utf-8", "replace"))
                        off += vlen
                if cur is None:
                    cur = {"columns": [], "rows": [], "tag": None,
                           "error": None, "notices": []}
                    results.append(cur)
                cur["rows"].append(vals)
            elif typ == b"C":    # CommandComplete
                tag = payload.rstrip(b"\x00").decode()
                if cur is None or cur["tag"] is not None:
                    cur = {"columns": None, "rows": [], "tag": tag,
                           "error": None, "notices": []}
                    results.append(cur)
                else:
                    cur["tag"] = tag
                cur = None
            elif typ == b"E":    # ErrorResponse
                f = self._err_fields(payload)
                # psql discards a RowDescription that is followed by an
                # error before any row/tag; mirror that display.
                if (results and results[-1]["columns"] is not None
                        and not results[-1]["rows"]
                        and results[-1]["tag"] is None):
                    results.pop()
                results.append({"columns": None, "rows": [], "tag": None,
                                "error": f, "notices": []})
                cur = None
            elif typ == b"N":    # NoticeResponse
                f = self._err_fields(payload)
                results.append({"columns": None, "rows": [], "tag": None,
                                "error": None,
                                "notices": [f.get("M", "")]})
            elif typ == b"I":    # EmptyQueryResponse
                results.append({"columns": None, "rows": [], "tag": None,
                                "error": None, "notices": []})
            elif typ == b"Z":    # ReadyForQuery
                break
            # S (ParameterStatus), A (NotificationResponse): ignore
        return results

    def close(self):
        try:
            self.sock.sendall(b"X" + struct.pack("!I", 4))
            self.sock.close()
        except OSError:
            pass


# --------------------------------------------------------------------------
# SQL script splitting
# --------------------------------------------------------------------------

def split_statements(text):
    """Split a .sql script into statements.

    Handles -- line comments, /* */ block comments, '...' strings with ''
    escapes, and "..." quoted identifiers. Comments are dropped (they are
    documentation for reviewers, e.g. DEVIATION notes, not output).
    """
    stmts, cur = [], []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == "-" and text[i:i + 2] == "--":
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif c == "/" and text[i:i + 2] == "/*":
            j = text.find("*/", i + 2)
            i = n if j < 0 else j + 2
            cur.append(" ")
        elif c in "'\"":
            j = i + 1
            while j < n:
                if text[j] == c:
                    if text[j + 1:j + 2] == c:
                        j += 2
                        continue
                    break
                j += 1
            cur.append(text[i:j + 1])
            i = j + 1
        elif c == ";":
            stmt = "".join(cur).strip()
            if stmt:
                stmts.append(stmt)
            cur = []
            i += 1
        else:
            cur.append(c)
            i += 1
    tail = "".join(cur).strip()
    if tail:
        stmts.append(tail)
    return stmts


def format_results(stmt, results):
    lines = [" ".join(stmt.split()) + ";"]
    for r in results:
        for notice in r["notices"]:
            lines.append("NOTICE: " + notice)
        if r["error"] is not None:
            f = r["error"]
            lines.append("ERROR: %s: %s" % (f.get("C", "?????"),
                                            f.get("M", "")))
            if "D" in f:
                lines.append("DETAIL: " + f["D"])
            if "H" in f:
                lines.append("HINT: " + f["H"])
        elif r["columns"] is not None:
            lines.append(" | ".join(r["columns"]))
            for row in r["rows"]:
                lines.append(" | ".join("NULL" if v is None else v
                                         for v in row))
            lines.append("(%d row%s)" % (len(r["rows"]),
                                          "" if len(r["rows"]) == 1 else "s"))
            if r["tag"]:
                lines.append(r["tag"])
        elif r["tag"]:
            lines.append(r["tag"])
    return lines


# --------------------------------------------------------------------------
# Server management
# --------------------------------------------------------------------------

def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


class Server:
    def __init__(self, binary, keep=False):
        self.binary = binary
        self.keep = keep
        self.datadir = tempfile.mkdtemp(prefix="simplepg-regress-")
        self.port = free_port()
        self.proc = None
        self.log = None

    def start(self):
        r = subprocess.run([self.binary, "--initdb", "-D", self.datadir],
                           capture_output=True, text=True, timeout=120)
        if r.returncode != 0:
            raise RuntimeError("initdb failed:\n" + r.stdout + r.stderr)
        logpath = os.path.join(self.datadir, "server.log")
        self.log = open(logpath, "wb")
        self.proc = subprocess.Popen(
            [self.binary, "-D", self.datadir, "-p", str(self.port),
             "-k", ""],
            stdout=self.log, stderr=subprocess.STDOUT)
        deadline = time.time() + 30
        while time.time() < deadline:
            if self.proc.poll() is not None:
                raise RuntimeError("server exited early; log:\n" +
                                   open(logpath).read())
            try:
                conn = Connection("127.0.0.1", self.port)
                conn.close()
                return
            except (OSError, PgError):
                time.sleep(0.1)
        raise RuntimeError("server did not become ready; log:\n" +
                           open(logpath).read())

    def stop(self):
        if self.proc is not None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()
        if self.log is not None:
            self.log.close()
        if not self.keep:
            shutil.rmtree(self.datadir, ignore_errors=True)
        else:
            print("data directory kept at " + self.datadir)


# --------------------------------------------------------------------------
# Runner
# --------------------------------------------------------------------------

def run_file(conn, path):
    with open(path) as f:
        stmts = split_statements(f.read())
    out = []
    for stmt in stmts:
        out.extend(format_results(stmt, conn.query(stmt)))
    return "\n".join(out) + "\n", len(stmts)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--update-expected", action="store_true",
                    help="rewrite test/expected/*.out from actual output "
                         "(review the diff against PostgreSQL behavior!)")
    ap.add_argument("--binary", default=DEFAULT_BINARY,
                    help="simplepg binary (default: zig-out/bin/simplepg)")
    ap.add_argument("--keep", action="store_true",
                    help="keep the temporary data directory")
    ap.add_argument("tests", nargs="*",
                    help="test names to run (default: all test/sql/*.sql)")
    args = ap.parse_args()

    if not os.path.exists(args.binary):
        print("binary not found: %s\nbuild first: zig build "
              "-Dparser-gen=false" % args.binary, file=sys.stderr)
        return 2

    names = args.tests or sorted(
        f[:-4] for f in os.listdir(SQL_DIR) if f.endswith(".sql"))
    if not names:
        print("no tests found in " + SQL_DIR, file=sys.stderr)
        return 2

    server = Server(args.binary, keep=args.keep)
    failures = 0
    total_stmts = 0
    try:
        server.start()
        for name in names:
            sql_path = os.path.join(SQL_DIR, name + ".sql")
            exp_path = os.path.join(EXPECTED_DIR, name + ".out")
            # Fresh connection per file so session state cannot leak.
            conn = Connection("127.0.0.1", server.port)
            try:
                actual, nstmt = run_file(conn, sql_path)
            finally:
                conn.close()
            total_stmts += nstmt
            if args.update_expected:
                with open(exp_path, "w") as f:
                    f.write(actual)
                print("updated  %s (%d statements)" % (name, nstmt))
                continue
            if not os.path.exists(exp_path):
                print("FAIL     %s: missing expected file %s"
                      % (name, exp_path))
                failures += 1
                continue
            with open(exp_path) as f:
                expected = f.read()
            if actual == expected:
                print("ok       %s (%d statements)" % (name, nstmt))
            else:
                failures += 1
                print("FAIL     %s (%d statements)" % (name, nstmt))
                diff = difflib.unified_diff(
                    expected.splitlines(keepends=True),
                    actual.splitlines(keepends=True),
                    fromfile="expected/" + name + ".out",
                    tofile="actual/" + name + ".out")
                sys.stdout.writelines(diff)
    finally:
        server.stop()

    print("----")
    if args.update_expected:
        print("expected outputs updated for %d file(s), %d statements; "
              "review before committing" % (len(names), total_stmts))
        return 0
    print("%d/%d files passed, %d statements total"
          % (len(names) - failures, len(names), total_stmts))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
