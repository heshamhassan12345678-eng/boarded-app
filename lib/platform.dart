import 'package:flutter/foundation.dart';

/// Windows, macOS or Linux: the app runs full screen, once, and has its own Exit button.
/// (Phones and tablets close apps from the system, so there it has none.)
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.macOS ||
  TargetPlatform.linux => true,
  _ => false,
};
