"""Local HTTP test server and cache database helpers; no executable tests."""

from collections import Counter
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import sqlite3
import tempfile
import threading
from unittest.mock import patch

from collision_cache_fixture import reference, signed_crc
import fetch_collision_cache as fetcher


class CacheServerFixture:
    def setUp(self):
        super().setUp()
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.output = Path(self.temp.name) / "cache"
        self.routes = {}
        self.requests = Counter()
        lock = threading.Lock()
        routes, requests = self.routes, self.requests

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                with lock:
                    requests[self.path] += 1
                    data = routes.get(self.path)
                if data is None:
                    self.send_error(404)
                    return
                self.send_response(200)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *_):
                pass

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.thread.join)
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        base_url = f"http://127.0.0.1:{self.server.server_port}"
        patched = patch.object(fetcher, "BASE_URL", base_url)
        patched.start()
        self.addCleanup(patched.stop)

    def set_catalog(self, *entries):
        self.routes["/caches.json"] = json.dumps(entries).encode()

    def set_index(self, cache_id, index, entries, protocol=7, flags=0, compression=0):
        ref = reference(entries, protocol, flags, compression)
        self.routes[f"/caches/runescape/{cache_id}/archives/255/groups/{index}.dat"] = ref
        for group_id, payload, version, _ in entries:
            path = (f"/caches/runescape/archives/{index}/groups/{group_id}"
                    f"/versions/{version}/checksums/{signed_crc(payload)}.dat")
            self.routes[path] = payload
        return ref

    def rows(self, index):
        with closing(sqlite3.connect(self.output / f"js5-{index}.jcache")) as db:
            return db.execute("SELECT KEY, DATA, CRC, VERSION FROM cache ORDER BY KEY").fetchall()

    def row_hashes(self, index):
        with closing(sqlite3.connect(self.output / f"js5-{index}.jcache")) as db:
            return db.execute("SELECT KEY, DATA_SHA256 FROM cache ORDER BY KEY").fetchall()
