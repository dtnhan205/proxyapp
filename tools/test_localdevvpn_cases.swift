typealias VPNInterface = LocalDevVPNDetectionPolicy.Interface
var checks = 0
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    precondition(value(), message)
    checks += 1
}
func adapter(_ address: String, name: String = "utun5", peer: String = "", up: Bool = true) -> VPNInterface {
    VPNInterface(name: name, address: address, peerAddress: peer, isUp: up)
}
func match(_ rows: [VPNInterface], route: String? = nil) -> LocalDevVPNDetectionPolicy.Match? {
    LocalDevVPNDetectionPolicy.match(rows, routedLocalAddress: route)
}

for address in ["10.7.1.1", "10.7.0.0", "10.7.0.2"] {
    let result = match([adapter(address, peer: address)])
    check(result?.deviceIP == "10.7.0.1", "The peer/device address must not become the local tunnel IP")
    check(result?.tunnelIP == address, "Detect default, legacy and /30 tunnel addresses")
}
check(match([adapter("10.7.1.1", up: false)]) == nil, "Ignore a disconnected/down tunnel")
check(match([adapter("10.7.0.1", name: "en0")], route: "10.7.0.1") == nil, "Wi-Fi on the same subnet is not a VPN")
check(match([adapter("10.8.0.2")], route: "192.168.1.20") == nil, "Do not label an unrelated VPN whose route does not reach the peer")
check(match([adapter("fe80::1")]) == nil, "Ignore unrelated IPv6 tunnel entries")
check(match([]) == nil, "No interface means not detected")
check(match([adapter("10.7.6.2")]) == nil, "A custom address requires routing evidence")
check(match([adapter("10.7.6.2")], route: "10.7.6.2")?.tunnelIP == "10.7.6.2", "Accept an active custom tunnel routed to the device peer")
check(match([adapter("10.7.6.2")], route: "192.168.1.20") == nil, "Reject a route using Wi-Fi instead of the tunnel")
check(match([adapter("172.20.4.8")], route: "172.20.4.8")?.tunnelIP == "172.20.4.8", "Accept a custom tunnel IP when the peer route selects it")
check(match([adapter("172.20.4.8")], route: "192.168.1.20") == nil, "Reject a custom tunnel whose peer route uses Wi-Fi")
check(match([adapter("10.7.1.999")]) == nil, "Reject malformed IPv4")
check(match([adapter("10.7.0.1", peer: "10.7.1.1")])?.tunnelIP == "10.7.1.1", "Handle legacy interface/peer orientation")

// Model foreground refresh after enabling and disabling VPN. Results must not
// retain the initial disconnected state or a previous active utun address.
let sequence: [[VPNInterface]] = [[], [adapter("10.7.1.1")], [], [adapter("10.7.0.2", name: "utun9")]]
let states = sequence.map { match($0) != nil }
check(states == [false, true, false, true], "Refresh must follow enable, disable and re-enable")
check(match(sequence.last!)?.interfaceName == "utun9", "Do not cache an old utun interface name")
print("LocalDevVPN detection regression checks passed: \(checks)")
