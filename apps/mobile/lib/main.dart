import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ui/common.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final notices = await rootBundle.loadString('assets/native-notices.txt');
    yield LicenseEntryWithLineBreaks(const ['OpenCV 4.14.0', 'Shooting Companion'], notices);
  });
  try {
    final book = Logbook(await getApplicationSupportDirectory());
    await book.initialize();
    runApp(LogApp(book));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Je logboek kon niet worden geopend. Controleer de vrije opslagruimte en herstart de app. Je gegevens zijn niet gewist.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
