enum ScanResult: Equatable {
    case noDialog
    case alreadyAttempted
    case blocked(String)
    case pressed(Int32)
    case uncertain(Int32)
}
