import 'package:flutter/widgets.dart';
import 'package:fisilti/i18n/i18n.dart';

extension I18nContext on BuildContext {
  String tr(String key) => I18n.of(this).t(key);
}
