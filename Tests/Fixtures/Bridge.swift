#!/usr/bin/swift
import Foundation

func write(_ line: String) {
    FileHandle.standardOutput.write(Data((line + "\n").utf8))
}

while let line = readLine() {
    guard let request = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
          let id = request["id"] as? Int else { continue }
    switch request["method"] as? String {
    case "initialize":
        write(#"{"id":\#(id),"result":{"protocolVersion":"2025-06-18","capabilities":{}}}"#)
    case "tools/list":
        write(#"{"id":\#(id),"result":{"tools":[{"name":"Example","inputSchema":{"type":"object"}}]}}"#)
    case "tools/call":
        let params = request["params"] as? [String: Any]
        if params?["name"] as? String == "Disconnect" { exit(0) }
        write(#"{"id":\#(id),"result":{"content":[{"type":"text","text":"last reply"}]}}"#)
        exit(0)
    default:
        exit(1)
    }
}
