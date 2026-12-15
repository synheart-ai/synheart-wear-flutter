import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synheart_wear/synheart_wear.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Map<String, String>> captureHeaders(
    Future<void> Function() call,
  ) async {
    late Map<String, String> seen;
    final client = MockClient((req) async {
      seen = req.headers;
      return http.Response('{"status":"disconnected"}', 200);
    });
    await http.runWithClient(call, () => client);
    return seen;
  }

  Future<Map<String, String>> noSignature({
    required String method,
    required Uri url,
    List<int>? bodyBytes,
  }) async =>
      const <String, String>{};

  Future<Map<String, String>> proof({
    required String method,
    required Uri url,
    List<int>? bodyBytes,
  }) async =>
      const {'X-Synheart-Proof': 'proof'};

  group('WHOOP', () {
    WhoopProvider provider(WearRequestSigner signer) => WhoopProvider(
          appId: 'app_1',
          apiKey: 'key_1',
          loadFromStorage: false,
          signRequest: signer,
        );

    test('sends the app credentials when the signer returns no headers',
        () async {
      final h = await captureHeaders(
        () => provider(noSignature).disconnect('user_1'),
      );
      expect(h['x-app-id'], 'app_1');
      expect(h['x-app-key'], 'key_1');
    });

    test('sends only the signer headers when it signs', () async {
      final h = await captureHeaders(
        () => provider(proof).disconnect('user_1'),
      );
      expect(h['X-Synheart-Proof'], 'proof');
      expect(h.containsKey('x-app-key'), isFalse);
    });
  });

  group('Garmin', () {
    GarminProvider provider(WearRequestSigner signer) => GarminProvider(
          appId: 'app_1',
          apiKey: 'key_1',
          loadFromStorage: false,
          signRequest: signer,
        );

    test('sends the app credentials when the signer returns no headers',
        () async {
      final h = await captureHeaders(
        () => provider(noSignature).disconnect('user_1'),
      );
      expect(h['x-app-id'], 'app_1');
      expect(h['x-app-key'], 'key_1');
    });

    test('sends only the signer headers when it signs', () async {
      final h = await captureHeaders(
        () => provider(proof).disconnect('user_1'),
      );
      expect(h['X-Synheart-Proof'], 'proof');
      expect(h.containsKey('x-app-key'), isFalse);
    });
  });
}
