import UIKit
import WebKit

/// Messages between the page (window.webkit.messageHandlers.amana / window.amanaNative) and native code.
final class Bridge: NSObject, WKScriptMessageHandler {
    static let shared = Bridge()

    weak var webView: WKWebView?
    private var pageReady = false
    private var pending: [String] = []

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            pageReady = true
            pending.forEach(run)
            pending.removeAll()
            Reminders.requestIfUndecided()
            Location.shared.request()
            Player.shared.sendState()
        case "play":
            Player.shared.play(body)
        case "control":
            Player.shared.control(body["action"] as? String ?? "")
        case "schedule":
            Reminders.schedule(body["items"] as? [[String: Any]] ?? [])
        case "requestPermission":
            Reminders.requestPermission()
        case "requestLocation":
            Location.shared.request(openSettings: body["openSettings"] as? Bool ?? false)
        default:
            break
        }
    }

    // MARK: native → page

    func sendState(_ state: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: state),
              let json = String(data: data, encoding: .utf8) else { return }
        call("window.amanaNative&&window.amanaNative.state(\(json))", queueIfNotReady: false)
    }

    func openBlock(_ index: Int, start: Bool) {
        call("window.amanaNative.openBlock(\(index),\(start))")
    }

    func sendPermission(_ status: String) {
        call("window.amanaNative.permission(\"\(status)\")")
    }

    func sendLocation(latitude: Double, longitude: Double, name: String?) {
        let nameJSON = name.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed) }
            .flatMap { String(data: $0, encoding: .utf8) } ?? "null"
        call("window.amanaNative.location(\(latitude),\(longitude),\(nameJSON))")
    }

    func sendLocationDenied() {
        call("window.amanaNative.locationDenied()")
    }

    /// Runs JavaScript in the page; calls made before the page has loaded wait for it.
    private func call(_ js: String, queueIfNotReady: Bool = true) {
        guard pageReady else {
            if queueIfNotReady { pending.append(js) }
            return
        }
        run(js)
    }

    private func run(_ js: String) {
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }
}
