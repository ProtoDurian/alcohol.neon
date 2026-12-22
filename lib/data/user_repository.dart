import '../core/problem.dart';
import '../generated/zinc/models/create_user_req.dart';
import '../generated/zinc/models/user_principal_res.dart';
import '../generated/zinc/models/user_res.dart';
import '../networking/api_client.dart';

/// zinc `/User` endpoints. zinc's API version is `1.0` (path `/api/v1.0/...`),
/// mirroring alcohol.argon's generated client.
class UserRepository {
  final ApiClient _api;
  UserRepository(this._api);

  static const _base = '/api/v1.0/User';

  /// Idempotently provisions the zinc user from Logto tokens — run once after the
  /// first sign-in. zinc verifies the tokens and creates/returns the user.
  Future<Result<UserPrincipalRes>> create({
    required String idToken,
    required String accessToken,
  }) {
    return _api.post(
      _base,
      CreateUserReq(idToken: idToken, accessToken: accessToken).toJson(),
      (j) => UserPrincipalRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// The signed-in user's full profile (`GET /User/Me/All`).
  Future<Result<UserRes>> me() {
    return _api.get(
      '$_base/Me/All',
      (j) => UserRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Gives zinc Apple's one-use authorization code from an Apple sign-in
  /// (`PUT /User/Me/Apple`, 204), within Apple's 5 minutes. zinc swaps it for
  /// Apple's refresh token, which it needs to disconnect Apple when the
  /// account is deleted. 400 `apple_code_rejected` and 503
  /// `apple_unavailable` never stop the sign-in.
  Future<Result<void>> saveAppleCode(String authorizationCode) {
    return _api.put('$_base/Me/Apple', {
      'authorizationCode': authorizationCode,
    }, (_) {});
  }

  /// Whether zinc holds an Apple token for the user (`GET /User/Me/Apple`).
  /// False for a user who never signed in with Apple, too.
  Future<Result<bool>> hasAppleToken() {
    return _api.get(
      '$_base/Me/Apple',
      (j) => (j as Map<String, Object?>)['hasToken'] == true,
    );
  }

  /// Permanently deletes the signed-in user's own account (`DELETE /User/Me`).
  /// zinc takes the user id from the token (never a param), hard-deletes all personal
  /// data, anonymize-retains the donation ledger, and purges the Logto identity. Returns
  /// `Err` with a 409 `Problem` when deletion is blocked by an outstanding debt.
  /// [appleCode], from an Apple sheet shown just now because zinc holds no
  /// Apple token, lets zinc disconnect Apple; Apple never changes the result.
  Future<Result<void>> deleteMe({String? appleCode}) {
    return _api.delete(
      '$_base/Me',
      extraHeaders: {'X-Apple-Authorization-Code': ?appleCode},
    );
  }
}
