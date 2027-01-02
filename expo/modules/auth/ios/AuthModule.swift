import ExpoModulesCore
import GoogleSignIn
import UIKit

public final class GoogleSubscriber: ExpoAppDelegateSubscriber {
  public func application(_ app: UIApplication, open url: URL,
                          options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    GIDSignIn.sharedInstance.handle(url)
  }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask,
                  willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
    completionHandler(nil)
  }
}

public final class AuthModule: Module {
  private func privateFile(_ key: String) throws -> URL {
    guard key.range(of: "^[a-z_]+$", options: .regularExpression) != nil else {
      throw CocoaError(.fileReadInvalidFileName)
    }
    let folder = try FileManager.default.url(for: .applicationSupportDirectory,
                                            in: .userDomainMask, appropriateFor: nil, create: true)
    return folder.appendingPathComponent(key + ".json")
  }

  public func definition() -> ModuleDefinition {
    Name("PichuAuth")
    Property("timezone") { TimeZone.current.identifier }
    Property("packageName") { Bundle.main.bundleIdentifier ?? "" }
    Function("readPrivate") { (key: String) -> String? in
      try? String(contentsOf: self.privateFile(key), encoding: .utf8)
    }
    AsyncFunction("writePrivate") { (key: String, value: String?) in
      let file = try self.privateFile(key)
      if let value {
        try value.write(to: file, atomically: true, encoding: .utf8)
      } else if FileManager.default.fileExists(atPath: file.path) {
        try FileManager.default.removeItem(at: file)
      }
    }
    AsyncFunction("google") { (server: String, promise: Promise) in
      guard let client = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
            let controller = self.appContext?.utilities?.currentViewController() else {
        promise.reject("ERR_GOOGLE", "Google unavailable")
        return
      }
      let google = GIDSignIn.sharedInstance
      google.configuration = GIDConfiguration(clientID: client, serverClientID: server)
      google.signOut()
      google.signIn(withPresenting: controller) { response, error in
        if (error as NSError?)?.code == GIDSignInError.canceled.rawValue {
          promise.resolve(nil)
        } else if let token = response?.user.idToken?.tokenString {
          promise.resolve(token)
        } else {
          promise.reject("ERR_GOOGLE", "Google sign-in failed")
        }
      }
    }.runOnQueue(.main)

    AsyncFunction("request") { (address: String, method: String, headers: [String: String], body: String?, promise: Promise) in
      guard let url = URL(string: address), url.scheme == "https" else {
        promise.reject("ERR_HTTP", "Invalid URL")
        return
      }
      let config = URLSessionConfiguration.ephemeral
      config.httpShouldSetCookies = false
      config.httpCookieStorage = nil
      config.urlCache = nil
      config.timeoutIntervalForResource = 30
      let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
      var request = URLRequest(url: url)
      request.httpMethod = method
      request.allHTTPHeaderFields = headers
      request.httpBody = body?.data(using: .utf8)
      session.dataTask(with: request) { data, response, _ in
        guard let http = response as? HTTPURLResponse, let data else {
          promise.reject("ERR_HTTP", "Request failed")
          return
        }
        let fields = http.allHeaderFields as? [String: String] ?? [:]
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
        let result: [String: Any] = [
          "status": http.statusCode,
          "location": http.value(forHTTPHeaderField: "Location") ?? "",
          "cookies": cookies.map { "\($0.name)=\($0.value)" },
          "body": String(decoding: data, as: UTF8.self)
        ]
        promise.resolve(result)
      }.resume()
      session.finishTasksAndInvalidate()
    }
  }
}
