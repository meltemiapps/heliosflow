#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Stands in for a Victron GX on port 5502 of this Mac, for tests only."""
import socketserver, struct
R = {840: 525, 841: 65536 - 100, 842: 65536 - 525, 843: 88, 850: 1234, 817: 1700, 818: 0, 819: 0}
class H(socketserver.StreamRequestHandler):
    def handle(self):
        while len(q := self.rfile.read(12)) == 12:
            t, _, _, unit, fn, a, n = struct.unpack(">HHHBBHH", q)
            ok = unit == 100 and fn == 3 and all(a + i in R for i in range(n))
            body = bytes([unit, 3, 2 * n]) + b"".join(struct.pack(">H", R[a + i]) for i in range(n)) if ok else bytes([unit, 0x83, 2])
            self.wfile.write(struct.pack(">HHH", t, 0, len(body)) + body)
socketserver.ThreadingTCPServer.allow_reuse_address = True
socketserver.ThreadingTCPServer(("127.0.0.1", 5502), H).serve_forever()
