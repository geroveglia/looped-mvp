import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart';

/// Shares an image straight into the Instagram Stories composer.
///
/// Backed by a method channel in `MainActivity.kt` rather than a plugin: the
/// `social_share` package that used to do this is abandoned and no longer
/// compiles, and the underlying Instagram intent is three lines of Kotlin.
///
/// Every method returns `false` instead of throwing, so callers can fall back
/// to the system share sheet. It returns `false` when:
///   * the platform is not Android (see [_iosNote]),
///   * [AppConfig.facebookAppId] is empty — Instagram rejects the intent
///     without a registered app id,
///   * Instagram is not installed,
///   * the intent fails for any other reason.
class InstagramShareService {
  static const MethodChannel _channel =
      MethodChannel('com.looped.app/instagram');

  /// iOS uses a different mechanism entirely (the `instagram-stories://share`
  /// URL scheme plus a pasteboard item, and a `LSApplicationQueriesSchemes`
  /// entry in Info.plist). It is not wired up because the iOS target has never
  /// been built — see the iOS section of the root README.
  static const String _iosNote = 'Android only for now';

  /// Whether direct sharing can be attempted at all. Cheap, no platform call.
  static bool get isSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      AppConfig.facebookAppId.isNotEmpty;

  /// Whether Instagram is actually installed. Involves a platform call, so
  /// prefer [isSupported] for cheap checks such as showing/hiding a button.
  static Future<bool> isAvailable() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isInstagramInstalled') ?? false;
    } on PlatformException catch (e) {
      debugPrint('[instagram] availability check failed: ${e.message}');
      return false;
    }
  }

  /// Opens the Stories composer with [imageBytes] as the background.
  ///
  /// Returns `false` if the caller should fall back to the system share sheet.
  static Future<bool> shareToStories(Uint8List imageBytes) async {
    if (!isSupported) {
      debugPrint('[instagram] direct share unavailable ($_iosNote)');
      return false;
    }

    try {
      // Must land in the cache directory: res/xml/filepaths.xml only exposes
      // <cache-path> to the FileProvider, so a file written anywhere else
      // cannot be turned into a content:// URI.
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/looped_story.png');
      await file.writeAsBytes(imageBytes, flush: true);

      final shared = await _channel.invokeMethod<bool>('shareToStories', {
        'filePath': file.path,
        'facebookAppId': AppConfig.facebookAppId,
      });
      return shared ?? false;
    } catch (e) {
      debugPrint('[instagram] direct share failed: $e');
      return false;
    }
  }
}
