import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synheart_wear/synheart_wear.dart';

const _connectionsBody = '''
{
  "connections": [
    {
      "vendor": "whoop",
      "project_id": "",
      "status": "active",
      "scopes": ["read:profile", "read:recovery"],
      "connected_at": "2026-12-01T10:00:00Z",
      "updated_at": "2026-12-02T10:00:00Z"
    },
    {"vendor": "garmin", "status": "transferred"},
    {"vendor": "oura", "status": "paused"}
  ]
}
''';

const _devicesBody = '''
{
  "vendor": "whoop",
  "project_id": "",
  "status": "active",
  "vendor_user_id": "16482711",
  "connected_at": "2026-12-01T10:00:00Z",
  "devices": [
    {
      "device_id": "dev_a",
      "platform": "ios",
      "bound_at": "2026-12-01T10:00:00Z",
      "current": true
    },
    {"device_id": "dev_b", "bound_at": "2026-12-03T08:12:44Z"}
  ]
}
''';

void main() {
  group('parseVendorConnections', () {
    test('reads every connection and its status', () {
      final list = parseVendorConnections(200, _connectionsBody);
      expect(list, hasLength(3));
      expect(list[0].vendor, 'whoop');
      expect(list[0].status, VendorConnectionStatus.active);
      expect(list[0].scopes, ['read:profile', 'read:recovery']);
      expect(list[0].connectedAt, DateTime.utc(2026, 12, 1, 10));
      expect(list[1].status, VendorConnectionStatus.transferred);
      expect(list[1].projectId, '');
      expect(list[1].connectedAt, isNull);
      expect(list[2].status, VendorConnectionStatus.unknown);
    });

    test('an empty reply is an empty list', () {
      expect(parseVendorConnections(200, '{"connections":[]}'), isEmpty);
      expect(parseVendorConnections(200, '{}'), isEmpty);
    });

    test('any other status throws', () {
      expect(
        () => parseVendorConnections(401, 'denied'),
        throwsA(
          isA<VendorConnectionsException>().having(
            (e) => e.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
    });
  });

  group('parseVendorConnectionDevices', () {
    test('reads the connection and its devices', () {
      final r = parseVendorConnectionDevices(200, _devicesBody)!;
      expect(r.vendor, 'whoop');
      expect(r.status, VendorConnectionStatus.active);
      expect(r.vendorUserId, '16482711');
      expect(r.devices, hasLength(2));
      expect(r.devices[0].platform, 'ios');
      expect(r.devices[0].current, isTrue);
      expect(r.devices[1].platform, isNull);
      expect(r.devices[1].current, isFalse);
      expect(r.devices[1].boundAt, DateTime.utc(2026, 12, 3, 8, 12, 44));
      expect(r.currentDevice?.deviceId, 'dev_a');
    });

    test('a connection made before device binding has no devices', () {
      final r = parseVendorConnectionDevices(
        200,
        '{"vendor":"whoop","status":"active","devices":[]}',
      )!;
      expect(r.devices, isEmpty);
      expect(r.currentDevice, isNull);
      expect(r.vendorUserId, isNull);
    });

    test('404 connection not found is null', () {
      expect(
        parseVendorConnectionDevices(404, '{"error":"connection not found"}'),
        isNull,
      );
    });

    test('a gateway 404 throws', () {
      expect(
        () => parseVendorConnectionDevices(404, '404 page not found'),
        throwsA(isA<VendorConnectionsException>()),
      );
    });

    test('a server error throws', () {
      expect(
        () => parseVendorConnectionDevices(500, 'oops'),
        throwsA(isA<VendorConnectionsException>()),
      );
    });
  });

  group('requests', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<(Uri, T)> capture<T>(
      Future<T> Function() call,
      http.Response reply,
    ) async {
      late Uri seen;
      final client = MockClient((req) async {
        expect(req.method, 'GET');
        seen = req.url;
        return reply;
      });
      final result = await http.runWithClient(call, () => client);
      return (seen, result);
    }

    WhoopProvider whoop() => WhoopProvider(
      baseUrl: 'https://api.example.test/wear/v1',
      appId: 'app_1',
      userId: 'user_1',
      loadFromStorage: false,
    );

    test('WHOOP lists connections with app_id and user_id', () async {
      final (uri, list) = await capture(
        () => whoop().listConnections(),
        http.Response(_connectionsBody, 200),
      );
      expect(uri.path, '/wear/v1/connections');
      expect(uri.queryParameters, {'app_id': 'app_1', 'user_id': 'user_1'});
      expect(list, hasLength(3));
    });

    test('WHOOP lists devices on its own connection', () async {
      final (uri, devices) = await capture(
        () => whoop().listDevices(),
        http.Response(_devicesBody, 200),
      );
      expect(uri.path, '/wear/v1/connections/whoop/devices');
      expect(uri.queryParameters, {'app_id': 'app_1', 'user_id': 'user_1'});
      expect(devices?.devices, hasLength(2));
    });

    test('Garmin lists devices on its own connection', () async {
      final (uri, devices) = await capture(
        () => GarminProvider(
          baseUrl: 'https://api.example.test/wear/v1',
          appId: 'app_1',
          loadFromStorage: false,
        ).listDevices(userId: 'user_2'),
        http.Response('{"error":"connection not found"}', 404),
      );
      expect(uri.path, '/wear/v1/connections/garmin/devices');
      expect(uri.queryParameters['user_id'], 'user_2');
      expect(devices, isNull);
    });

    test('no user id makes no request', () async {
      final client = MockClient((_) async => fail('no request expected'));
      final p = WhoopProvider(appId: 'app_1', loadFromStorage: false);
      await http.runWithClient(() async {
        expect(await p.listConnections(), isEmpty);
        expect(await p.listDevices(), isNull);
      }, () => client);
    });
  });
}
