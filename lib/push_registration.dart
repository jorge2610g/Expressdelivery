/// Share only concurrent registrations. A later attempt must reach the server
/// again, including after a failure or a change of session.
class PushRegistrations {
  final _pending = <(String, String, String), Future<bool>>{};

  Future<bool> register({
    required String session,
    required String channel,
    required String token,
    required Future<bool> Function() send,
  }) {
    final key = (session, channel, token);
    return _pending.putIfAbsent(
      key,
      () => Future.sync(send).whenComplete(() {
        _pending.remove(key);
      }),
    );
  }
}
