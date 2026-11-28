import Foundation

enum Config {
    // The www host: revlog.me redirects, and a redirect would drop the sign-in token.
    static let siteURL = URL(string: "https://www.revlog.me")!

    // In Debug builds, enable REVLOG_API_URL in the Revlog scheme to use a local server.
    static var apiURL: URL {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["REVLOG_API_URL"],
           let url = URL(string: override) {
            return url.appending(path: "api/v1")
        }
        #endif
        return siteURL.appending(path: "api/v1")
    }
}
