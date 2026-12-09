import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synheart_wear/synheart_wear.dart';

void main() {
  group('vendorDisconnectOutcome', () {
    test('200 is disconnected', () {
      expect(
        vendorDisconnectOutcome(
          200,
          '{"success":true,"status":"disconnected","scope":"all"}',
        ),
        VendorDisconnectOutcome.disconnected,
      );
    });

    test('200 device_unbound is deviceUnbound', () {
      expect(
        vendorDisconnectOutcome(
          200,
          '{"success":true,"status":"device_unbound","scope":"device"}',
        ),
        VendorDisconnectOutcome.deviceUnbound,
      );
    });

    test('204 is disconnected', () {
      expect(
        vendorDisconnectOutcome(204, ''),
        VendorDisconnectOutcome.disconnected,
      );
    });

    test('202 revocation_pending counts as disconnected', () {
      expect(
        vendorDisconnectOutcome(
          202,
          '{"success":true,"status":"revocation_pending","scope":"all"}',
        ),
        VendorDisconnectOutcome.revocationPending,
      );
    });

    test('404 connection not found is already disconnected', () {
      expect(
        vendorDisconnectOutcome(404, '{"error":"connection not found"}'),
        VendorDisconnectOutcome.alreadyDisconnected,
      );
    });

    test('a gateway 404 for a missing route is a failure', () {
      expect(vendorDisconnectOutcome(404, '404 page not found'), isNull);
    });

    test('a refused request is a failure', () {
      expect(
        vendorDisconnectOutcome(
          401,
          '{"error":"device attestation is not valid for this request"}',
        ),
        isNull,
      );
    });

    test('server errors are failures', () {
      expect(vendorDisconnectOutcome(500, 'internal error'), isNull);
      expect(vendorDisconnectOutcome(503, ''), isNull);
    });

    test('validation errors are failures', () {
      expect(
        vendorDisconnectOutcome(400, "scope must be 'all' or 'device'"),
        isNull,
      );
    });
  });

  test('scope names match the service query values', () {
    expect(VendorDisconnectScope.all.name, 'all');
    expect(VendorDisconnectScope.device.name, 'device');
  });

  test('VendorDisconnectException names the vendor and status', () {
    const e = VendorDisconnectException(
      vendor: 'whoop',
      statusCode: 401,
      body: 'denied',
    );
    expect(e, isA<Exception>());
    expect(e.toString(), 'VendorDisconnectException(whoop, HTTP 401): denied');
  });

  group('disconnect request', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<Uri> captureWhoop(
      Future<void> Function(WhoopProvider p) call,
    ) async {
      late Uri seen;
      final client = MockClient((req) async {
        seen = req.url;
        return http.Response('{"status":"disconnected"}', 200);
      });
      await http.runWithClient(
        () => call(WhoopProvider(appId: 'app_1', loadFromStorage: false)),
        () => client,
      );
      return seen;
    }

    test('sends device_id with a device-scoped disconnect', () async {
      final uri = await captureWhoop(
        (p) => p.disconnect(
          'user_1',
          scope: VendorDisconnectScope.device,
          deviceId: 'dev_1',
        ),
      );
      expect(uri.queryParameters['scope'], 'device');
      expect(uri.queryParameters['device_id'], 'dev_1');
    });

    test('leaves device_id out when none is given', () async {
      final uri = await captureWhoop((p) => p.disconnect('user_1'));
      expect(uri.queryParameters['scope'], 'all');
      expect(uri.queryParameters.containsKey('device_id'), isFalse);
    });

    test('Garmin sends device_id too', () async {
      late Uri seen;
      final client = MockClient((req) async {
        seen = req.url;
        return http.Response('{"status":"device_unbound"}', 200);
      });
      final outcome = await http.runWithClient(
        () => GarminProvider(appId: 'app_1', loadFromStorage: false).disconnect(
          'user_1',
          scope: VendorDisconnectScope.device,
          deviceId: 'dev_1',
        ),
        () => client,
      );
      expect(seen.queryParameters['device_id'], 'dev_1');
      expect(outcome, VendorDisconnectOutcome.deviceUnbound);
    });
  });
}
