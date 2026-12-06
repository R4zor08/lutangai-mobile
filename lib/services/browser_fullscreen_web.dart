// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

Future<void> enterBrowserFullscreenImpl() async {
  final el = html.document.documentElement;
  if (el == null) return;
  try {
    await el.requestFullscreen();
  } catch (_) {}
}

Future<void> exitBrowserFullscreenImpl() async {
  try {
    if (html.document.fullscreenElement != null) {
      html.document.exitFullscreen();
    }
  } catch (_) {}
}

bool get isBrowserFullscreenSupportedImpl => true;

bool get isBrowserFullscreenImpl => html.document.fullscreenElement != null;
