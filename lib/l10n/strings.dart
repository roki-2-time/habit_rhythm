import 'package:flutter/widgets.dart';

String tr(BuildContext context, String ru, String kk, String en) =>
    switch (Localizations.localeOf(context).languageCode) {
      'kk' => kk,
      'en' => en,
      _ => ru,
    };
