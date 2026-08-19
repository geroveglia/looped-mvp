import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:looped_app/config.dart';
import 'package:looped_app/services/instagram_share_service.dart';

/// Guards the fallback contract: whenever direct sharing cannot work,
/// [InstagramShareService] must report failure quietly so the caller drops
/// through to the system share sheet. A regression here is invisible in code
/// review and shows up as a share button that does nothing.
void main() {
  // Required before touching defaultBinaryMessenger to install mock handlers.
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.looped.app/instagram');
  final bytes = Uint8List.fromList(List<int>.filled(16, 0));

  final log = <MethodCall>[];

  setUp(() {
    log.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      log.add(call);
      return true;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('is unsupported on iOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(InstagramShareService.isSupported, isFalse);
  });

  test('support on Android tracks whether a Facebook App ID is configured', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(
      InstagramShareService.isSupported,
      AppConfig.facebookAppId.isNotEmpty,
      reason: 'isSupported must follow AppConfig.facebookAppId — Instagram '
          'rejects an ADD_TO_STORY intent without a registered app id',
    );
  });

  test('reports unavailable without touching the channel when unsupported', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    expect(await InstagramShareService.isAvailable(), isFalse);
    expect(log, isEmpty);
  });

  test('declines to share without touching the channel when unsupported',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    expect(await InstagramShareService.shareToStories(bytes), isFalse);
    expect(
      log,
      isEmpty,
      reason: 'no image should be written or intent fired on an unsupported '
          'platform — the caller falls back to the system share sheet',
    );
  });

  test('returns false instead of throwing when the platform side fails',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'BOOM');
    });

    expect(await InstagramShareService.isAvailable(), isFalse);
    expect(await InstagramShareService.shareToStories(bytes), isFalse);
  });
}
