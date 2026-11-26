import 'package:flutter/services.dart' show appFlavor;

/// Donation page (Ko-fi) the F-Droid build opens instead of the Play Billing
/// sheet.
const donateUrl = 'https://ko-fi.com/development_lauti';

/// True in the F-Droid build (`flutter build apk --flavor fdroid`), which
/// has no Play Billing. Tests and desktop runs have no flavor and act like
/// the Play build.
bool get useDonateLink => appFlavor == 'fdroid';
