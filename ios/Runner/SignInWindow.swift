import AuthenticationServices
import Flutter
import UIKit

/// Shows the server's sign-in page in Apple's window for it.
/// The other side is `SignInWindow` in `lib/src/auth/sign_in_page.dart`.
final class SignInWindow: NSObject, ASWebAuthenticationPresentationContextProviding {
  private var session: ASWebAuthenticationSession?
  private var result: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(name: "georeport/sign_in", binaryMessenger: messenger)
    // The channel keeps this object for as long as the engine runs.
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "open":
        self.open(call.arguments, result)
      case "close":
        self.close()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func open(_ arguments: Any?, _ result: @escaping FlutterResult) {
    close()
    guard let arguments = arguments as? [String: String],
      let url = arguments["url"].flatMap(URL.init(string:)),
      let scheme = arguments["scheme"]
    else {
      result(FlutterError(code: "arguments", message: nil, details: nil))
      return
    }
    weak var opened: ASWebAuthenticationSession?
    let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) {
      [weak self] link, error in
      // Not for a session that was closed from here: that one has answered.
      guard let self, let current = self.session, current === opened else { return }
      if let link {
        self.finish(link.absoluteString)
      } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
        self.finish(nil)
      } else {
        self.finish(FlutterError(code: "failed", message: error?.localizedDescription, details: nil))
      }
    }
    opened = session
    session.presentationContextProvider = self
    self.session = session
    self.result = result
    if !session.start() {
      finish(FlutterError(code: "failed", message: nil, details: nil))
    }
  }

  private func close() {
    let open = session
    finish(nil)
    open?.cancel()
  }

  /// Answers the app once per session.
  private func finish(_ answer: Any?) {
    let result = self.result
    self.result = nil
    session = nil
    result?(answer)
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    return windows.first(where: \.isKeyWindow) ?? windows.first ?? ASPresentationAnchor()
  }
}
