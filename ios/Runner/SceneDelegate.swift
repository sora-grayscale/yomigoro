import Flutter
import UIKit

/// Reading cards of friends (.orcard, #35) opened with the app from the Files
/// app, a messenger or AirDrop. Counterpart of MainActivity.kt on Android:
/// Dart takes the pending card over the "openreads_ja/cards" channel and is
/// told when another one arrives while the app is open.
class SceneDelegate: FlutterSceneDelegate {
  // maxSealedBytes in lib/core/helpers/sealed_card.dart
  private static let maxCardBytes = 8 * 1024 * 1024

  // a card opened with the app, until Dart takes it
  private var pendingCard: Data?

  // a file opened with the app that it couldn't read, to tell why
  private var pendingRefused = false
  private var channel: FlutterMethodChannel?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    setUpChannel()
    take(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    if take(URLContexts) {
      channel?.invokeMethod("cardAvailable", arguments: nil)
    }
  }

  private func setUpChannel() {
    guard channel == nil,
      let flutter = window?.rootViewController as? FlutterViewController
    else { return }
    channel = FlutterMethodChannel(
      name: "openreads_ja/cards", binaryMessenger: flutter.binaryMessenger)
    channel?.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "takeCard":
        let card = self.pendingCard
        let refused = self.pendingRefused
        self.pendingCard = nil
        self.pendingRefused = false
        if let card = card {
          result(FlutterStandardTypedData(bytes: card))
        } else if refused {
          result(FlutterError(code: "not_readable", message: nil, details: nil))
        } else {
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // false when nothing was opened, e.g. a launch from the Home Screen
  @discardableResult
  private func take(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard let context = contexts.first(where: { $0.url.isFileURL }) else { return false }
    if let bytes = read(context) {
      pendingCard = bytes
      pendingRefused = false
    } else {
      pendingCard = nil
      pendingRefused = true
    }
    return true
  }

  // cards are small, a big file is not read
  private func read(_ context: UIOpenURLContext) -> Data? {
    let url = context.url
    let scoped = url.startAccessingSecurityScopedResource()
    defer {
      if scoped { url.stopAccessingSecurityScopedResource() }
      // a file copied into Documents/Inbox for the app is not kept
      if !context.options.openInPlace { try? FileManager.default.removeItem(at: url) }
    }
    guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      size <= SceneDelegate.maxCardBytes
    else { return nil }
    guard let data = try? Data(contentsOf: url), data.count <= SceneDelegate.maxCardBytes
    else { return nil }
    return data
  }
}
