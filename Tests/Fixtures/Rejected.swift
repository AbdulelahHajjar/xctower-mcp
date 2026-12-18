#!/usr/bin/swift
import Foundation

if readLine() != nil {
    print(#"{"jsonrpc":"2.0","id":1,"error":{"code":-32000,"message":"No focused workspace"}}"#)
}
