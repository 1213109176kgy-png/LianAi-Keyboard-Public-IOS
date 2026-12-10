import Foundation

public enum AppStoreUpdate {
  public static func pageURL(appID: String) -> URL? {
    guard !appID.isEmpty, appID.allSatisfy({ $0.isASCII && $0.isNumber }),
      let number = UInt64(appID), number > 0
    else { return nil }
    return URL(string: "https://apps.apple.com/app/id\(number)")
  }

  /// A configured Apple ID opens immediately. Before it is configured, resolve
  /// the exact bundle identifier from Apple's public catalog after publication.
  public static func pageURL(
    bundleID: String, configuredID: String?, country: String,
    transport: any HTTPTransport = URLSessionTransport()
  ) async throws -> URL {
    if let configuredID, let url = pageURL(appID: configuredID) { return url }
    guard let app = try await listing(bundleID: bundleID, country: country, transport: transport),
      let id = app.trackId, let url = pageURL(appID: String(id))
    else { throw ClientError.message("暂未找到此应用的 App Store 页面，请稍后重试") }
    return url
  }

  public static func availableVersion(
    bundleID: String, country: String, installedVersion: String,
    transport: any HTTPTransport = URLSessionTransport()
  ) async throws -> String? {
    guard let app = try await listing(bundleID: bundleID, country: country, transport: transport),
      let version = app.version,
      let published = versionComponents(version), let installed = versionComponents(installedVersion),
      installed.lexicographicallyPrecedes(published)
    else { return nil }
    return version
  }

  private static func versionComponents(_ version: String) -> [UInt]? {
    let parts = version.split(separator: ".", omittingEmptySubsequences: false)
    guard !parts.isEmpty else { return nil }
    var numbers: [UInt] = []
    for part in parts {
      guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = UInt(part)
      else { return nil }
      numbers.append(number)
    }
    // App Store versions such as 1.5 and 1.5.0 denote the same release.
    while numbers.last == 0 { numbers.removeLast() }
    return numbers
  }

  private struct Listing: Decodable {
    var bundleId: String?
    var trackId: UInt64?
    var version: String?
  }

  private static func listing(bundleID: String, country: String, transport: any HTTPTransport)
    async throws -> Listing?
  {
    var lookup = URLComponents(string: "https://itunes.apple.com/lookup")!
    lookup.queryItems = [URLQueryItem(name: "bundleId", value: bundleID),
      URLQueryItem(name: "country", value: country)]
    var request = URLRequest(url: lookup.url!)
    request.timeoutInterval = 15
    request.cachePolicy = .reloadIgnoringLocalCacheData
    let (data, response) = try await transport.data(for: request)
    guard (200..<300).contains(response.statusCode) else {
      throw ClientError.message("暂时无法连接 App Store，请稍后重试")
    }
    struct Response: Decodable { var results: [Listing] }
    let responseBody = try JSONDecoder().decode(Response.self, from: data)
    return responseBody.results.first { $0.bundleId == bundleID }
  }
}
