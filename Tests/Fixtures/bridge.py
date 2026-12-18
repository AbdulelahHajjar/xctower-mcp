#!/usr/bin/python3 -I
import json
import sys


def reply(request_id, result):
    print(json.dumps({"id": request_id, "result": result}), flush=True)


for line in sys.stdin:
    request = json.loads(line)
    request_id = request.get("id")
    if not isinstance(request_id, int):
        continue
    method = request.get("method")
    if method == "initialize":
        reply(request_id, {"protocolVersion": "2025-06-18", "capabilities": {}})
    elif method == "tools/list":
        reply(request_id, {"tools": [{"name": "Example", "inputSchema": {"type": "object"}}]})
    elif method == "tools/call":
        if request.get("params", {}).get("name") != "Disconnect":
            reply(request_id, {"content": [{"type": "text", "text": "last reply"}]})
        break
    else:
        sys.exit(1)
