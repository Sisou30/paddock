import Foundation
import Network
import Observation

/// Access to the home network, asked before the sign-in: iOS only lets the app reach Home Assistant at home
/// (an IP address, homeassistant.local) once the person has allowed "Local network", and the very first
/// request fails while iOS asks. Looking for Home Assistant on the network makes iOS ask at a moment we choose,
/// and Home Assistant announces itself there (`_home-assistant._tcp`, with its address): the sign-in can be
/// filled in already.
@MainActor
@Observable
final class LocalNetworkAccess {
    enum State: Equatable { case idle, asking, granted, denied }
    private(set) var state: State = .idle
    /// A Home Assistant that announced itself: its name and the address it gives for the home network.
    private(set) var found: (name: String, url: String)?

    @ObservationIgnored private var browser: NWBrowser?

    /// Asked once, on this device, before the first sign-in.
    static var asked: Bool {
        get { UserDefaults.standard.bool(forKey: "localNetwork.asked") }
        set { UserDefaults.standard.set(newValue, forKey: "localNetwork.asked") }
    }

    func request() {
        stop()
        state = .asking
        let parameters = NWParameters()
        parameters.includePeerToPeer = false
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_home-assistant._tcp", domain: nil), using: parameters)
        b.stateUpdateHandler = { [weak self] s in Task { @MainActor in self?.changed(s) } }
        b.browseResultsChangedHandler = { [weak self] results, _ in Task { @MainActor in self?.seen(results) } }
        b.start(queue: .main)
        browser = b
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    private func changed(_ s: NWBrowser.State) {
        switch s {
        case .waiting(let error), .failed(let error):
            // the person said no (or said no before): iOS refuses the search by policy
            if case .dns(let code) = error, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) { state = .denied }
        default: break
        }
    }

    private func seen(_ results: Set<NWBrowser.Result>) {
        guard !results.isEmpty else { return }
        state = .granted   // something answered on the home network: access is on
        for r in results {
            guard case .bonjour(let txt) = r.metadata else { continue }
            let url = [txt["internal_url"], txt["base_url"]].compactMap { $0 }.first { !$0.isEmpty }
            if let url, let clean = HALogin.clean(url) {
                let name: String
                if case .service(let n, _, _, _) = r.endpoint { name = txt["location_name"] ?? n } else { name = txt["location_name"] ?? "Home Assistant" }
                found = (name, clean)
                return
            }
        }
    }
}
