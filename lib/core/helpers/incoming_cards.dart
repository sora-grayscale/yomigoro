import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// A file was too big or couldn't be read
class CardReadException implements Exception {}

/// Reading cards opened or shared with the app from another app (#35),
/// read by MainActivity.kt on Android and SceneDelegate.swift on iOS
class IncomingCards {
  static const _channel = MethodChannel('openreads_ja/cards');

  // a provider that never answers doesn't hold up the next cards
  static const _timeout = Duration(seconds: 60);

  static bool _taking = false;
  static bool _again = false;

  /// Calls [onCard] for a card the app was opened with and for the cards
  /// shared later, one at a time
  static void listen(
    Future<void> Function(List<int> bytes) onCard,
    void Function() onError,
  ) {
    if (!Platform.isAndroid && !Platform.isIOS) return;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'cardAvailable') await _take(onCard, onError);
    });
    _take(onCard, onError);
  }

  static Future<void> _take(
    Future<void> Function(List<int> bytes) onCard,
    void Function() onError,
  ) async {
    // a card shared while one is being imported waits for it
    if (_taking) {
      _again = true;
      return;
    }
    _taking = true;
    try {
      do {
        _again = false;
        Uint8List? bytes;
        try {
          bytes = await _channel
              .invokeMethod<Uint8List>('takeCard')
              .timeout(_timeout);
        } on PlatformException {
          onError();
        } on TimeoutException {
          onError();
        }
        if (bytes != null) await onCard(bytes);
      } while (_again);
    } finally {
      _taking = false;
    }
  }

  /// The bytes of a file picked with SAF on Android, read whole but not
  /// more than a card can be
  static Future<Uint8List?> readUri(String uri) async {
    try {
      return await _channel
          .invokeMethod<Uint8List>('readUri', {'uri': uri}).timeout(_timeout);
    } on PlatformException {
      throw CardReadException();
    } on TimeoutException {
      throw CardReadException();
    }
  }
}
