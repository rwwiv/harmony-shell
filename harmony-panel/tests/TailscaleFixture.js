.pragma library
function snapshot(state) {
    return {tailscale: state || "connected", profile: "one", tailnet: "example.test", ips: ["100.64.0.1"],
        exitNode: "100.64.0.2", acceptDns: true, acceptRoutes: false, allowLan: false, health: false, canToggle: true,
        accounts: [{id: "one", label: "demo@example.test", tailnet: "example.test", selected: true},
                   {id: "two", label: "work@example.test", tailnet: "work.test", selected: false}],
        exits: [{id: "node1", address: "100.64.0.2", label: "Home gateway", online: true},
                {id: "node2", address: "100.64.0.3", label: "Travel gateway", online: false}]};
}
