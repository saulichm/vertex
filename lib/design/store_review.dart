import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The rating dialog of the store.
///
/// Only the App Store build has one: the dialog belongs to the system,
/// which also decides whether it appears (at most a few times a year,
/// and never once the user has switched such requests off). The app
/// neither sees the rating nor learns whether the dialog was shown.
abstract final class VxStoreReview {
  static const MethodChannel _channel = MethodChannel(
    'de.saulich.vertex/store_review',
  );

  /// Whether this platform has a rating dialog the app can ask for.
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Asks the system to show the dialog. Errors are swallowed: a
  /// rating is never needed to use the app.
  static Future<void> request() async {
    try {
      await _channel.invokeMethod<void>('requestReview');
    } on PlatformException {
      // No dialog this time.
    } on MissingPluginException {
      // A build without the native side.
    }
  }
}
