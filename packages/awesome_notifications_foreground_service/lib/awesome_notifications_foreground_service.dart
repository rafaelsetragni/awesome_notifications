/// Android foreground services for awesome_notifications.
///
/// [AndroidForegroundService] starts, updates and stops a foreground service
/// whose notification is a regular awesome notification. On any other platform
/// every method does nothing.
library;

export 'src/android_foreground_service.dart';
export 'src/android_foreground_service_constants.dart';
export 'src/foreground_service_type.dart';
export 'src/foreground_start_mode.dart';
