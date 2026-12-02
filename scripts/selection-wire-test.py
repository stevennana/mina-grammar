"""Run the installed selection UI against a loopback Chat Completions verifier."""
import json
import os
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

received = []

class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        wire = self.rfile.read(int(self.headers["Content-Length"]))
        try:
            assert b"CANARY" not in wire and b"R0lGODlh" not in wire
            payload = json.loads(wire)
            rows = json.loads(payload["messages"][-1]["content"].split("\n\n", 1)[1])
            prose = [row for row in rows if "text" in row]
            assert [row["text"] for row in prose] == ["We has news.", "Please checks this."]
            assert {"code","image"}.issubset({row.get("omit") for row in rows})
            output = [{"id": row["id"], "text": text} for row, text in zip(prose, ["We have news.", "Please check this."])]
            received.append(True)
            time.sleep(0.4)  # Allow the stale-target case to move the caret during the request.
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps({"choices":[{"finish_reason":"stop","message":{"content":json.dumps(output)}}]}).encode())
        except (AssertionError, ValueError, KeyError):
            self.send_error(422, "Unsafe or unexpected wire payload")

    def log_message(self, *args):
        pass

with HTTPServer(("127.0.0.1", 0), Handler) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    env = dict(os.environ, LLM_BASE=f"http://127.0.0.1:{server.server_port}/v1", MODEL="fixture", TOKEN="fixture")
    for case in sys.argv[2:] or ["--selection-textedit", "--selection-copy", "--selection-chrome", "--selection-attachment", "--selection-stale"]:
        before = len(received)
        subprocess.run(["scripts/test-editors.sh", sys.argv[1], case], env=env, check=True)
        assert len(received) == before + 1
    print(f"Verified {len(received)} serialized request(s); zero protected canaries.")
