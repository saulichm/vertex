import CoreSpotlight
import Flutter
import StoreKit
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Terms under which Spotlight finds Vertex in addition to the app name.
  private static let spotlightKeywords = [
    "Calculator", "Scientific calculator", "Graphing calculator", "Math",
  ]

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    registerSpotlightKeywords()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Creates a Spotlight entry that opens the app. It stays on the device
  /// (no public index); a failure only costs this search hit.
  private func registerSpotlightKeywords() {
    guard CSSearchableIndex.isIndexingAvailable() else { return }
    let attributes = CSSearchableItemAttributeSet(contentType: .text)
    attributes.title = "Vertex"
    attributes.contentDescription = "Scientific calculator"
    attributes.keywords = Self.spotlightKeywords
    let item = CSSearchableItem(
      uniqueIdentifier: "app",
      domainIdentifier: "de.saulich.vertex",
      attributeSet: attributes
    )
    item.expirationDate = Date.distantFuture
    CSSearchableIndex.default().indexSearchableItems([item]) { _ in }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerStoreReviewChannel(engineBridge.applicationRegistrar.messenger())
  }

  /// Lets the app ask for the rating dialog of the App Store
  /// (`lib/design/store_review.dart`). The system decides whether the
  /// dialog appears; the app learns nothing about the rating.
  private func registerStoreReviewChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "de.saulich.vertex/store_review",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "requestReview" else {
        result(FlutterMethodNotImplemented)
        return
      }
      Task { @MainActor in
        let scene = UIApplication.shared.connectedScenes
          .compactMap { $0 as? UIWindowScene }
          .first { $0.activationState == .foregroundActive }
        if let scene {
          AppStore.requestReview(in: scene)
        }
      }
      result(nil)
    }
  }
}
