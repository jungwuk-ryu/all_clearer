import 'dart:io';

import 'package:flutter/services.dart';

/// 테스트에서도 실제 글꼴로 그립니다.
Future<void> loadAppFonts() async {
  for (final family in [
    'AllClearSans',
    'AllClearDigits',
    'AllClearIcons',
    'AllClearIconsFill',
  ]) {
    final bytes = File('assets/fonts/$family.ttf').readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}
