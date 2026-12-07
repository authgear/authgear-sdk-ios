import Foundation

/// The `code` of a login link or an account recovery link, or nil when the link cannot be read or has none.
func authflowLinkCode(_ link: URL) -> String? {
    guard let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
          let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
          !code.isEmpty
    else {
        return nil
    }
    return code
}
