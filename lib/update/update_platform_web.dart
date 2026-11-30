import 'update_platform.dart';

/// The browser: no in-app updates (the Mac app updates through `tool/mac.sh`).
UpdatePlatform createUpdatePlatform() => const NoUpdatePlatform();
