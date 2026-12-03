/// Deliberately simple, deterministic strength check for the vault password.
/// Length is what protects an Argon2id-wrapped key; variety adds a little.
library;

const int minPasswordLength = 10;

class PasswordStrength {
  const PasswordStrength(this.segments, this.label, this.acceptable);

  /// 0 (empty) to 4 filled segments.
  final int segments;
  final String label;

  /// True when the password may be used.
  final bool acceptable;

  static PasswordStrength of(String p) {
    if (p.isEmpty) return const PasswordStrength(0, '', false);
    final length = p.runes.length;
    if (length < minPasswordLength) {
      return const PasswordStrength(1, 'Too short', false);
    }
    if (p.runes.toSet().length < 5) {
      return const PasswordStrength(1, 'Too simple', false);
    }
    final classes = [
      RegExp(r'[a-z]'),
      RegExp(r'[A-Z]'),
      RegExp(r'[0-9]'),
      RegExp(r'[^A-Za-z0-9]'),
    ].where((r) => r.hasMatch(p)).length;
    var score = 2;
    if (length >= 14) score++;
    if (classes >= 3) score++;
    return switch (score.clamp(2, 4)) {
      2 => const PasswordStrength(2, 'Okay', true),
      3 => const PasswordStrength(3, 'Good', true),
      _ => const PasswordStrength(4, 'Strong', true),
    };
  }
}
