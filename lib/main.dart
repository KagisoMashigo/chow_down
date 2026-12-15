import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/phone_alarm.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['Outfit', 'Lato']) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
  });
  final kitchen = Kitchen(await getApplicationSupportDirectory(), PhoneAlarm());
  runApp(ChowDown(kitchen));
  // Neither holds up the first screen.
  unawaited(kitchen.account.start());
  unawaited(kitchen.cookbook.tidyPhotos());
}
