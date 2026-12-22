import 'package:app_template/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

extension BuildContextL10nExtension on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
}

abstract class ILocalized {
  String getLocalized(AppLocalizations l10n);
}

class Localized implements ILocalized {
  final String Function(AppLocalizations) fn;

  static final empty = Localized((_) => '');

  const Localized(this.fn);

  @override
  String getLocalized(AppLocalizations l10n) => fn(l10n);
}
