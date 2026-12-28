import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/services/services.dart';
import 'app/ui/design/shaders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_fontLicenses);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final (services, _) = await (AppServices.create(), AppShaders.load()).wait;
  // 첫 화면부터 작은 창과 나란히 열기를 보여줄지, 누가 글을 보냈는지 알아야 합니다.
  await (
    services.pip.prepare(),
    services.pages.prepare(),
    services.inbox.prepare(),
  ).wait;
  runApp(AllClearApp(services: services));
}

Stream<LicenseEntry> _fontLicenses() async* {
  yield LicenseEntryWithLineBreaks(
    const ['Pretendard', 'Roboto Flex'],
    await rootBundle.loadString('assets/fonts/OFL.txt'),
  );
  yield LicenseEntryWithLineBreaks(
    const ['Phosphor Icons'],
    await rootBundle.loadString('assets/fonts/PHOSPHOR.txt'),
  );
}
