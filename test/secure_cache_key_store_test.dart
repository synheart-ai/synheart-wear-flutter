import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synheart_wear/src/core/encryption_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every Android call keeps the host app\'s data on an error', () async {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    const store = SecureCacheKeyStore();
    await store.read();
    await store.write('key');
    await store.delete();

    expect([for (final c in calls) c.method], ['read', 'write', 'delete']);
    for (final call in calls) {
      final options = (call.arguments as Map)['options'] as Map;
      expect(options['resetOnError'], 'false', reason: call.method);
    }
  });
}
