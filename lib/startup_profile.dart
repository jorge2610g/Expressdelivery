/// Only created from a successful online read. A local fallback must never
/// seed the phone or mode decision in ConnectedExperience.
class StartupProfile {
  StartupProfile(this.row, this.sameSession, this.readAt);
  final Map<String, dynamic> row;
  final bool Function() sameSession;
  final DateTime readAt;

  Map<String, dynamic>? forAccount(String userId, DateTime now) {
    final age = now.difference(readAt);
    if (age.isNegative ||
        age >= const Duration(seconds: 30) ||
        row['id'] != userId ||
        !sameSession()) {
      return null;
    }
    return Map.of(row);
  }
}
