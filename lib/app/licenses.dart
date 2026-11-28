import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Registers licenses that Flutter does not collect from packages itself.
///
/// The Inter font ships directly as an asset in the app. The SIL Open
/// Font License requires its text to be distributed with the font.
void registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/LICENSE.txt');
    yield LicenseEntryWithLineBreaks(const ['Inter'], text);
  });
}
