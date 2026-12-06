import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled typefaces' SIL Open Font License texts to the app's
/// licence page (the OFL asks that the licence travel with the fonts).
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (family, asset) in const [
      ('Instrument Sans', 'assets/fonts/OFL-InstrumentSans.txt'),
      ('Instrument Serif', 'assets/fonts/OFL-InstrumentSerif.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString(asset));
    }
  });
}
