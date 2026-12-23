import '../core/problem.dart';
import '../networking/api_client.dart';

/// zinc's Device endpoints: this phone's push token (an FCM registration
/// token), so zinc can push to it.
class DeviceRepository {
  final ApiClient _api;
  DeviceRepository(this._api);

  static const base = '/api/v1.0/Device';

  Future<Result<void>> register(String userId, String token, String platform) =>
      _api.put('$base/$userId', {'token': token, 'platform': platform}, (_) {});
}
