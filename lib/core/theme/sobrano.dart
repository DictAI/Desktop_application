import 'package:flutter/material.dart';

/// Opt out for compatibility checks.
const sobranoPilot = bool.fromEnvironment('SOBRANO_DESIGN', defaultValue: true);

abstract final class InkTone {
  static const deep = Color(0xff0b2e2b);
  static const teal = Color(0xff1e5b53);
  static const green = Color(0xff4d9d8f);
  static const mint = Color(0xffa6f2e3);
  static const ice = Color(0xffe8faf4);

  static const background = Color(0xff060607);
  static const surface = Color(0xff19191b);
  static const elevated = Color(0xff29292c);
  static const border = Color(0xff3a3b3e);
  static const primary = Color(0xfffafafa);
  static const secondary = green;
  static const selected = surface;
  static const text = primary;
  static const muted = Color(0xffb0b1b8);
  static const disabled = Color(0xff86878e);
  static const success = mint;
  static const warning = Color(0xffffd18a);
  static const error = Color(0xffffaaa5);
  static const destructive = Color(0xffff908d);
  static const scrim = Color(0x88000000);
}

abstract final class Rhythm {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0;
  static const fieldRadius = 14.0, cardRadius = 18.0, sheetRadius = 26.0;
  static const tap = 48.0, action = 56.0, icon = 22.0, smallIcon = 18.0;
  static const inset = EdgeInsets.symmetric(horizontal: xl);
}

abstract final class SobranoType {
  static const recordingHeading = TextStyle(
    fontFamily: 'Manrope',
    fontSize: 32,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );
  static const display = TextStyle(
    fontFamily: 'CupertinoSystemDisplay',
    fontSize: 34,
    height: 40 / 36,
    letterSpacing: -.8,
    fontWeight: FontWeight.w500,
    color: InkTone.text,
  );
  static const title = TextStyle(
    fontFamily: 'CupertinoSystemDisplay',
    fontSize: 26,
    height: 32 / 26,
    letterSpacing: -0.5,
    fontWeight: FontWeight.w600,
    color: InkTone.text,
  );
  static const body = TextStyle(
    fontFamily: 'CupertinoSystemText',
    fontSize: 17,
    height: 23 / 17,
    letterSpacing: -0.3,
    color: InkTone.text,
    fontWeight: FontWeight.w400,
  );
  static final label = body.copyWith(fontWeight: FontWeight.w600);
  static const caption = TextStyle(
    fontFamily: 'CupertinoSystemText',
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: -0.12,
    color: InkTone.muted,
    fontWeight: FontWeight.w400,
  );
  static final smallLabel = caption.copyWith(fontWeight: FontWeight.w600);
}

abstract final class Pulse {
  static const curve = Curves.easeOutCubic;
  static const press = Duration(milliseconds: 110);
  static const select = Duration(milliseconds: 240);
  static const sheet = Duration(milliseconds: 310);
  static const orbit = Duration(milliseconds: 7200);
  static const cycle = Duration(milliseconds: 1320);
  static Duration time(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

abstract final class SobranoTheme {
  static final data = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: InkTone.background,
    colorScheme: const ColorScheme.dark(
      primary: InkTone.primary,
      onPrimary: InkTone.background,
      secondary: InkTone.mint,
      surface: InkTone.surface,
      onSurface: InkTone.text,
      error: InkTone.error,
    ),
    fontFamily: 'CupertinoSystemText',
    splashFactory: NoSplash.splashFactory,
    iconTheme: const IconThemeData(size: Rhythm.icon, color: InkTone.text),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: InkTone.mint,
      selectionColor: InkTone.teal,
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: InkTone.surface,
      rangePickerBackgroundColor: InkTone.background,
      rangePickerHeaderBackgroundColor: InkTone.surface,
      rangePickerHeaderForegroundColor: InkTone.text,
      rangePickerHeaderHeadlineStyle: SobranoType.body,
      rangePickerHeaderHelpStyle: SobranoType.caption,
      rangeSelectionBackgroundColor: InkTone.teal,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
