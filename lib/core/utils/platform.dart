import 'package:flutter/foundation.dart';

// Platform checks that respect `debugDefaultTargetPlatformOverride`, so widget tests can
// render the Android / iOS variants of a screen.
bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
bool get isPhoneOS => isAndroid || isIOS;
