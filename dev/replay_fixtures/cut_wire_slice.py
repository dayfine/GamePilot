"""Cuts the slice of a daemon wire log that one program step needs, as a log
Replay can run on its own.

  python3 cut_wire_slice.py LOG FIRST-LAST [FIRST-LAST...] > OUT

LOG is a run's wire.jsonl. Each FIRST-LAST is a range of its 1-based line
numbers, both ends kept: usually one, from the step's first client message
(its subscribe) to the last line it reads (the reply to its unsubscribe). A
second range restarts the step later in the run: the first range is then its
subscribe and the reply, the second the screen it starts on.

The slice starts with the log's own hello and its reply, so Replay's session
handshake sees what the live one did. Each frame keeps only the probes the
slice subscribes (another step's subscription left open adds nothing the step
reads). Only the program's connection is kept, its conn field dropped; request
ids are renumbered from 2 and batch ids from b1, in order, as a session that
sent only these requests numbers them. Lines are written compact, one JSON
object each.
"""

import json
import sys


def compact(obj):
    return json.dumps(obj, separators=(",", ":"))


def main():
    path = sys.argv[1]
    ranges = [tuple(int(n) for n in r.split("-")) for r in sys.argv[2:]]
    keep = set()
    with open(path) as f:
        lines = f.readlines()
    hello_in, hello_out = (json.loads(l) for l in lines[:2])
    conn = hello_in["conn"]
    out = []
    for o in (hello_in, hello_out):
        o.pop("conn", None)
        out.append(o)
    ids = {}
    batches = {}
    picked = [l for first, last in ranges for l in lines[first - 1 : last]]
    for raw in picked:
        o = json.loads(raw)
        other = o.get("conn") != conn
        if other and (o["dir"] == "in" or "id" in o["msg"]):
            continue
        o.pop("conn", None)
        msg = o["msg"]
        if msg.get("method") == "subscribe":
            keep.update(p["id"] for p in msg["params"]["probes"])
        if "id" in msg:
            msg["id"] = ids.setdefault(msg["id"], len(ids) + 2)
        for part in (msg.get("params"), msg.get("result")):
            if isinstance(part, dict) and "batch_id" in part:
                part["batch_id"] = batches.setdefault(
                    part["batch_id"], "b%d" % (len(batches) + 1)
                )
        if msg.get("method") == "frame":
            p = msg["params"]
            p["probes"] = {k: v for k, v in p["probes"].items() if k in keep}
        out.append(o)
    for o in out:
        sys.stdout.write(compact(o) + "\n")


if __name__ == "__main__":
    main()
