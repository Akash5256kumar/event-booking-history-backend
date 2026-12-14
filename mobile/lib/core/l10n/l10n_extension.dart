import 'package:flutter/widgets.dart';

import '../../l10n/gen/app_localizations.dart';

export '../../l10n/gen/app_localizations.dart';

/// `context.l10n.someKey` — the only way widgets read user-facing text.
extension L10nX on BuildContext {
  /// Generated localizations for the current locale.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
