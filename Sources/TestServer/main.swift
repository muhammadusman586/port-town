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

func start(_ arguments: String...) -> pid_t {
    var child: pid_t = 0
    var words = ([CommandLine.arguments[0]] + arguments).map { strdup($0) } + [nil]
    guard posix_spawn(&child, CommandLine.arguments[0], nil, nil, &words, environ) == 0 else { exit(1) }
    return child
}

func isInputClosed() -> Bool {
    var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    return poll(&input, 1, 100) > 0 && input.revents & Int16(POLLHUP) != 0
}

func watch(port: UInt16) -> Never {
    print(port, 0)
    fflush(stdout)
    while !isInputClosed() {
        var status: Int32 = 0
        waitpid(start("quiet", String(port)), &status, 0)
    }
    exit(0)
}

let mode = CommandLine.arguments.dropFirst().first ?? "one"
let wantedPort = CommandLine.arguments.dropFirst(2).first.flatMap { UInt16($0) } ?? 0

if mode == "hold" {
    waitForInputToClose()
    exit(0)
}

if mode == "watcher" { watch(port: wantedPort) }
if mode == "stubborn" { signal(SIGTERM, SIG_IGN) }

guard let port = listen(on: "127.0.0.1", port: wantedPort) else { exit(1) }

if mode == "quiet" {
    waitForInputToClose()
    exit(0)
}

if mode == "two-addresses", listen(on: "::1", port: port) == nil { exit(1) }
if mode == "two-ports", listen(on: "127.0.0.1", port: 0) == nil { exit(1) }

let child = mode == "shared" ? start("hold") : 0

print(port, child)
fflush(stdout)
waitForInputToClose()
