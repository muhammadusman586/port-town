import Darwin

func listen(on host: String, port: UInt16) -> UInt16? {
    var hints = addrinfo()
    hints.ai_socktype = SOCK_STREAM
    hints.ai_flags = AI_NUMERICHOST | AI_PASSIVE
    var found: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(host, String(port), &hints, &found) == 0, let address = found?.pointee else { return nil }
    defer { freeaddrinfo(found) }
    let server = socket(address.ai_family, SOCK_STREAM, 0)
    guard bind(server, address.ai_addr, address.ai_addrlen) == 0, Darwin.listen(server, 4) == 0 else { return nil }
    var bound = sockaddr_in6()
    var size = socklen_t(MemoryLayout<sockaddr_in6>.size)
    let result = withUnsafeMutablePointer(to: &bound) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(server, $0, &size) }
    }
    return result == 0 ? bound.sin6_port.byteSwapped : nil
}

func waitForInputToClose() {
    var byte: UInt8 = 0
    while read(STDIN_FILENO, &byte, 1) > 0 {}
}

let mode = CommandLine.arguments.dropFirst().first ?? "one"

if mode == "hold" {
    waitForInputToClose()
    exit(0)
}

guard let port = listen(on: "127.0.0.1", port: 0) else { exit(1) }

if mode == "two-addresses", listen(on: "::1", port: port) == nil { exit(1) }
if mode == "two-ports", listen(on: "127.0.0.1", port: 0) == nil { exit(1) }

var child: pid_t = 0
if mode == "shared" {
    var arguments: [UnsafeMutablePointer<CChar>?] = [strdup(CommandLine.arguments[0]), strdup("hold"), nil]
    guard posix_spawn(&child, CommandLine.arguments[0], nil, nil, &arguments, nil) == 0 else { exit(1) }
}

print(port, child)
fflush(stdout)
waitForInputToClose()
