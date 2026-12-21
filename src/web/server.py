#!/usr/bin/env python3
"""Web front end for impute.exe.

Serves one page (index.html, next to this file). Each request from the page
writes the uploaded CSV text to a temporary folder, runs impute.exe there, and
sends back the CSV files it wrote.

Run from the project folder, after `dune build`:
    python3 src/web/server.py
then open http://localhost:8080. Options: --exe PATH, --port PORT.
Needs only Python 3 (no packages to install).
"""

import argparse
import json
import subprocess
import sys
import tempfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PAGE = Path(__file__).resolve().parent / "index.html"

# Files impute.exe writes into its working folder. Keep in step with impute.ml.
IMPUTE_OUTPUT = "example1-impute_data.csv"
SYNTHETIC_MISSING_OUTPUT = "example2-synthetic_missing_data.csv"
SYNTHETIC_IMPUTE_OUTPUT = "example2-synthetic_impute_data.csv"

METHODS = ("em", "mice", "pm")
MAX_ROWS = 1_000_000
MAX_BODY_BYTES = 50_000_000


class BadRequest(Exception):
    """A problem with the request or the run. Its message is shown on the page."""


# ---------- Reading the request fields ----------

def text_field(fields, name):
    text = fields.get(name)
    if not isinstance(text, str) or text.strip() == "":
        raise BadRequest(f"The {name} file is missing or empty")
    return text


def method_field(fields):
    method = fields.get("method")
    if method not in METHODS:
        raise BadRequest("The method must be em, mice or pm")
    return method


def rows_field(fields):
    rows = fields.get("rows")
    # True and False count as integers in Python, so check the exact type.
    if type(rows) is not int or not 1 <= rows <= MAX_ROWS:
        raise BadRequest(f"The number of rows must be between 1 and {MAX_ROWS}")
    return rows


# ---------- Files and running the executable ----------

def write_file(folder, name, text):
    (Path(folder) / name).write_bytes(text.encode("utf-8"))


def read_output(folder, name):
    """Read a file that impute.exe should have written in [folder]."""
    path = Path(folder) / name
    if not path.is_file():
        raise BadRequest(f"impute.exe did not write {name}")
    return path.read_bytes().decode("utf-8", errors="replace")


def run_exe(exe, folder, args):
    """Run impute.exe with [args] inside [folder]. On failure, the error is what it printed."""
    done = subprocess.run(
        [exe, *args], cwd=folder, capture_output=True, encoding="utf-8", errors="replace"
    )
    if done.returncode != 0:
        printed = (done.stderr + done.stdout).strip()
        raise BadRequest(printed or f"impute.exe stopped with exit code {done.returncode}")


# ---------- The two actions ----------

def impute(exe, fields):
    """impute.exe impute data.csv vertices.csv edges.csv -m METHOD"""
    data = text_field(fields, "data")
    vertices = text_field(fields, "vertices")
    edges = text_field(fields, "edges")
    method = method_field(fields)
    with tempfile.TemporaryDirectory(prefix="impute-web") as folder:
        write_file(folder, "data.csv", data)
        write_file(folder, "vertices.csv", vertices)
        write_file(folder, "edges.csv", edges)
        run_exe(exe, folder, ["impute", "data.csv", "vertices.csv", "edges.csv", "-m", method])
        return {"imputed": read_output(folder, IMPUTE_OUTPUT)}


def synthetic(exe, fields):
    """impute.exe impute_from_synthetic vertices.csv edges.csv ROWS -m METHOD"""
    vertices = text_field(fields, "vertices")
    edges = text_field(fields, "edges")
    rows = rows_field(fields)
    method = method_field(fields)
    with tempfile.TemporaryDirectory(prefix="impute-web") as folder:
        write_file(folder, "vertices.csv", vertices)
        write_file(folder, "edges.csv", edges)
        run_exe(
            exe, folder,
            ["impute_from_synthetic", "vertices.csv", "edges.csv", str(rows), "-m", method],
        )
        return {
            "missing": read_output(folder, SYNTHETIC_MISSING_OUTPUT),
            "imputed": read_output(folder, SYNTHETIC_IMPUTE_OUTPUT),
        }


ACTIONS = {"/api/impute": impute, "/api/synthetic": synthetic}


# ---------- HTTP ----------

class Handler(BaseHTTPRequestHandler):
    exe = ""  # absolute path of impute.exe, set in main

    def reply(self, status, content_type, content):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    def reply_json(self, status, value):
        self.reply(status, "application/json", json.dumps(value).encode("utf-8"))

    def read_json(self):
        try:
            length = int(self.headers.get("Content-Length", ""))
        except ValueError:
            raise BadRequest("The request has no Content-Length") from None
        if not 0 <= length <= MAX_BODY_BYTES:
            raise BadRequest("The request is too large")
        try:
            fields = json.loads(self.rfile.read(length))
        except ValueError:
            raise BadRequest("The request is not valid JSON") from None
        if not isinstance(fields, dict):
            raise BadRequest("The request is not valid JSON")
        return fields

    def do_GET(self):
        if self.path == "/":
            # Read on every request, so an edit to index.html shows up on refresh.
            self.reply(200, "text/html; charset=utf-8", PAGE.read_bytes())
        else:
            self.reply(404, "text/plain", b"Not found")

    def do_POST(self):
        action = ACTIONS.get(self.path)
        if action is None:
            self.reply(404, "text/plain", b"Not found")
            return
        try:
            self.reply_json(200, action(self.exe, self.read_json()))
        except BadRequest as error:
            self.reply_json(400, {"error": str(error)})
        except OSError as error:
            self.reply_json(500, {"error": str(error)})


def main():
    parser = argparse.ArgumentParser(description="Web front end for impute.exe.")
    parser.add_argument("--exe", default="./impute.exe", help="impute.exe to run (default ./impute.exe)")
    parser.add_argument("--port", type=int, default=8080, help="port to listen on (default 8080)")
    args = parser.parse_args()

    # impute.exe runs inside a temporary folder, so its path must not be relative.
    exe = Path(args.exe).resolve()
    if not exe.is_file():
        sys.exit(f"server.py: {exe} not found. Build impute.exe first (dune build), or pass --exe PATH.")
    Handler.exe = str(exe)

    try:
        # Loopback only: the page is for this computer, not the network.
        server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    except OSError as error:
        sys.exit(f"server.py: cannot listen on port {args.port}: {error}")
    print(f"Open http://localhost:{args.port} in a browser (running {exe}). Ctrl-C to stop.", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print()


if __name__ == "__main__":
    main()
