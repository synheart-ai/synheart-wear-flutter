import 'dart:convert';

/// State of a vendor connection on the wear service.
enum VendorConnectionStatus {
  /// The connection is working.
  active,

  /// Disconnected. The service may still be retrying the revocation at the
  /// vendor; do not offer a second disconnect.
  revoked,

  /// Another user of the same app took over this vendor account. Offer to
  /// reconnect.
  transferred,

  /// A status this SDK version does not know.
  unknown;

  static VendorConnectionStatus parse(Object? value) {
    switch (value) {
      case 'active':
        return VendorConnectionStatus.active;
      case 'revoked':
        return VendorConnectionStatus.revoked;
      case 'transferred':
        return VendorConnectionStatus.transferred;
      default:
        return VendorConnectionStatus.unknown;
    }
  }
}

/// One vendor connection of a user, from `GET /connections`.
///
/// A caller that signs with a device proof only sees connections that device
/// completed the vendor authorization for.
class VendorConnection {
  const VendorConnection({
    required this.vendor,
    required this.status,
    this.projectId = '',
    this.scopes = const [],
    this.connectedAt,
    this.updatedAt,
  });

  /// Vendor name, e.g. `whoop` or `garmin`.
  final String vendor;
  final VendorConnectionStatus status;

  /// Empty when the connection was made without a project.
  final String projectId;

  /// OAuth scopes granted at the vendor.
  final List<String> scopes;
  final DateTime? connectedAt;
  final DateTime? updatedAt;

  factory VendorConnection.fromJson(Map<String, dynamic> json) {
    return VendorConnection(
      vendor: (json['vendor'] as String?) ?? '',
      status: VendorConnectionStatus.parse(json['status']),
      projectId: (json['project_id'] as String?) ?? '',
      scopes: [
        for (final s in (json['scopes'] as List?) ?? const []) s.toString(),
      ],
      connectedAt: _parseTime(json['connected_at']),
      updatedAt: _parseTime(json['updated_at']),
    );
  }
}

/// A device bound to a vendor connection.
class VendorBoundDevice {
  const VendorBoundDevice({
    required this.deviceId,
    this.platform,
    this.boundAt,
    this.current = false,
  });

  final String deviceId;

  /// `ios`, `android`, `macos`, `windows`, `linux` or `test`; null when the
  /// service does not know it.
  final String? platform;

  /// When this device completed the vendor authorization.
  final DateTime? boundAt;

  /// True for the device making the request. Always false for a caller that
  /// authenticates with an API key.
  final bool current;

  factory VendorBoundDevice.fromJson(Map<String, dynamic> json) {
    final platform = json['platform'];
    return VendorBoundDevice(
      deviceId: (json['device_id'] as String?) ?? '',
      platform: platform is String && platform.isNotEmpty ? platform : null,
      boundAt: _parseTime(json['bound_at']),
      current: json['current'] == true,
    );
  }
}

/// A vendor connection and the devices bound to it, from
/// `GET /connections/{vendor}/devices`.
class VendorConnectionDevices {
  const VendorConnectionDevices({
    required this.vendor,
    required this.status,
    this.projectId = '',
    this.vendorUserId,
    this.connectedAt,
    this.devices = const [],
  });

  final String vendor;
  final VendorConnectionStatus status;
  final String projectId;

  /// The account id at the vendor; null when the service does not know it.
  final String? vendorUserId;
  final DateTime? connectedAt;

  /// Empty for a connection made before devices were bound to connections.
  final List<VendorBoundDevice> devices;

  /// The device making the request, when it is bound.
  VendorBoundDevice? get currentDevice {
    for (final d in devices) {
      if (d.current) return d;
    }
    return null;
  }

  factory VendorConnectionDevices.fromJson(Map<String, dynamic> json) {
    final vendorUserId = json['vendor_user_id'];
    return VendorConnectionDevices(
      vendor: (json['vendor'] as String?) ?? '',
      status: VendorConnectionStatus.parse(json['status']),
      projectId: (json['project_id'] as String?) ?? '',
      vendorUserId: vendorUserId == null || vendorUserId.toString().isEmpty
          ? null
          : vendorUserId.toString(),
      connectedAt: _parseTime(json['connected_at']),
      devices: [
        for (final d in (json['devices'] as List?) ?? const [])
          if (d is Map) VendorBoundDevice.fromJson(d.cast<String, dynamic>()),
      ],
    );
  }
}

/// The wear service did not answer a connections request with a usable
/// reply.
class VendorConnectionsException implements Exception {
  const VendorConnectionsException({
    required this.statusCode,
    required this.body,
  });

  final int statusCode;

  /// Response body, for logs. Not for display.
  final String body;

  @override
  String toString() => 'VendorConnectionsException(HTTP $statusCode): $body';
}

/// Parses a `GET /connections` reply. Throws [VendorConnectionsException]
/// for any status other than 200.
List<VendorConnection> parseVendorConnections(int statusCode, String body) {
  if (statusCode != 200) {
    throw VendorConnectionsException(statusCode: statusCode, body: body);
  }
  final json = jsonDecode(body);
  final list = json is Map ? json['connections'] : null;
  return [
    for (final c in (list as List?) ?? const [])
      if (c is Map) VendorConnection.fromJson(c.cast<String, dynamic>()),
  ];
}

/// Parses a `GET /connections/{vendor}/devices` reply.
///
/// Returns null for `404 connection not found`: there is no connection, or
/// this device is not bound to it (the service answers both the same way). A
/// gateway 404 without that message, and any other status, throws
/// [VendorConnectionsException].
VendorConnectionDevices? parseVendorConnectionDevices(
  int statusCode,
  String body,
) {
  if (statusCode == 404 &&
      body.toLowerCase().contains('connection not found')) {
    return null;
  }
  if (statusCode != 200) {
    throw VendorConnectionsException(statusCode: statusCode, body: body);
  }
  final json = jsonDecode(body);
  if (json is! Map) {
    throw VendorConnectionsException(statusCode: statusCode, body: body);
  }
  return VendorConnectionDevices.fromJson(json.cast<String, dynamic>());
}

DateTime? _parseTime(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;
