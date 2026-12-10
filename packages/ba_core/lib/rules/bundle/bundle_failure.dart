enum BundleFailure { malformed, signatureInvalid, downgrade, invalidRule }
// downgrade to avoid fallback attacks
// implements - can-do relationship
// extends - is-a relationship

class BundleException implements Exception {
  BundleException(this.failure, this.message);

  final BundleFailure failure;

  final String message;

  @override
  String toString() => 'BundleException(${failure.name}): $message';
}
