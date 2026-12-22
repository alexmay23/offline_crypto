/// Session source used by `AuthenticatedAPI` when a request fails with an
/// expired session.
abstract class AuthClient {
  /// Attempts to refresh expired credentials.
  ///
  /// Returns `true` when the failed request can be retried.
  Future<bool> refreshSession();
}

/// Default client for apps that do not use authenticated requests yet.
class NoAuthClient implements AuthClient {
  const NoAuthClient();

  @override
  Future<bool> refreshSession() async => false;
}
