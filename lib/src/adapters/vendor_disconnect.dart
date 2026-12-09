/// What a disconnect removes.
enum VendorDisconnectScope {
  /// The whole vendor connection: tokens are revoked at the vendor and every
  /// device bound to it is unbound.
  all,

  /// Only this device's binding. The vendor connection, and other devices
  /// bound to it, stay.
  device,
}

/// What the wear service reported for a disconnect it accepted.
enum VendorDisconnectOutcome {
  /// The connection was removed (HTTP 200).
  disconnected,

  /// Only this device was unbound from the connection (HTTP 200,
  /// `device_unbound`), the reply to [VendorDisconnectScope.device]. The
  /// vendor connection itself stays.
  deviceUnbound,

  /// The connection is off for the customer, and the service is still
  /// retrying the revocation at the vendor (HTTP 202, `revocation_pending`).
  /// Treat it as disconnected.
  revocationPending,

  /// There was no connection to remove (HTTP 404, `connection not found`):
  /// it was already disconnected, belongs to another project, or this device
  /// is not bound to it. Treat it as disconnected.
  alreadyDisconnected,
}

/// The wear service did not accept a disconnect, so the vendor connection may
/// still exist on the server. Keep showing it as connected and let the user
/// retry.
class VendorDisconnectException implements Exception {
  const VendorDisconnectException({
    required this.vendor,
    required this.statusCode,
    required this.body,
  });

  /// Vendor name, e.g. `whoop` or `garmin`.
  final String vendor;

  /// HTTP status of the disconnect response.
  final int statusCode;

  /// Response body, for logs. Not for display.
  final String body;

  @override
  String toString() =>
      'VendorDisconnectException($vendor, HTTP $statusCode): $body';
}

/// Maps a disconnect response to an outcome, or `null` when the service did
/// not accept it.
///
/// A 404 counts as already disconnected only when the service says
/// `connection not found`. A 404 from the gateway itself (a route that does
/// not exist, `404 page not found`) says nothing about the connection, so it
/// is a failure.
VendorDisconnectOutcome? vendorDisconnectOutcome(int statusCode, String body) {
  switch (statusCode) {
    case 200:
      return body.contains('device_unbound')
          ? VendorDisconnectOutcome.deviceUnbound
          : VendorDisconnectOutcome.disconnected;
    case 204:
      return VendorDisconnectOutcome.disconnected;
    case 202:
      return VendorDisconnectOutcome.revocationPending;
    case 404:
      return body.toLowerCase().contains('connection not found')
          ? VendorDisconnectOutcome.alreadyDisconnected
          : null;
    default:
      return null;
  }
}
