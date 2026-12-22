"""A stand-in for the few OpenSearch and Dashboards calls housekeeping.sh makes during setup.

It keeps ISM policies with a sequence number, refuses an update whose sequence number is stale, and writes every
request it gets to the file named by its second argument, one line each: METHOD PATH BODY. Explain answers one index,
on the policy version INDEX_SEQ_NO (7 unless set). With NO_INDICES set there is none, and explain refuses with 400.
Usage: python3 fake_opensearch.py <port> <request log> [<policy id>=<min_index_age> ...]
"""
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

POLICY_PREFIX = "/_plugins/_ism/policies/"
policies = {}


def policy_with_age(age):
    return {
        "states": [
            {"name": "hot", "actions": [], "transitions": [{"state_name": "delete", "conditions": {"min_index_age": age}}]},
            {"name": "delete", "actions": [{"delete": {}}], "transitions": []},
        ]
    }


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self, status, body=None, empty=False):
        data = b"" if empty else json.dumps(body or {}, separators=(",", ":")).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def handle_any(self):
        url = urlparse(self.path)
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length).decode() if length else ""
        with open(sys.argv[2], "a") as log:
            log.write(f"{self.command} {self.path} {body.replace(chr(10), ' ')}\n")

        if url.path.startswith(POLICY_PREFIX):
            policy_id = url.path[len(POLICY_PREFIX):]
            if self.command == "GET":
                if policy_id not in policies:
                    return self.answer(404, {"error": "not found"})
                stored = policies[policy_id]
                return self.answer(200, {"_id": policy_id, "_seq_no": stored["seq_no"], "_primary_term": 1,
                                         "policy": dict(stored["policy"], policy_id=policy_id)})
            if self.command == "PUT":
                query = parse_qs(url.query)
                if policy_id in policies:
                    if query.get("if_seq_no") != [str(policies[policy_id]["seq_no"])] or query.get("if_primary_term") != ["1"]:
                        return self.answer(409, {"error": "version conflict"})
                seq_no = policies[policy_id]["seq_no"] + 1 if policy_id in policies else 0
                policies[policy_id] = {"seq_no": seq_no, "policy": json.loads(body)["policy"]}
                return self.answer(200, {"_id": policy_id, "_seq_no": seq_no, "_primary_term": 1})
        if url.path.startswith("/_cat/indices/") and os.environ.get("NO_INDICES"):
            return self.answer(200, None, empty=True)
        if url.path.startswith("/_plugins/_ism/explain/"):
            if os.environ.get("NO_INDICES"):
                return self.answer(400, {"error": "Validation Failed: 1: no documents to get;"})
            return self.answer(200, {"some-index": {"policy_seq_no": int(os.environ.get("INDEX_SEQ_NO", "7")),
                                                    "policy_primary_term": 1}, "total_managed_indices": 1})
        if url.path.startswith("/_plugins/_ism/change_policy/"):
            return self.answer(200, {"updated_indices": 1, "failures": False})
        return self.answer(200, {"acknowledged": True})

    do_GET = do_PUT = do_POST = handle_any


for pair in sys.argv[3:]:
    name, age = pair.split("=", 1)
    policies[name] = {"seq_no": 7, "policy": policy_with_age(age)}

HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
