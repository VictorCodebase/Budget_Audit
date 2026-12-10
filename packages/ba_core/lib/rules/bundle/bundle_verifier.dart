import 'dart:convert';
import 'dart:typed_data';

import 'bundle_failure.dart';
import 'rules_bundle.dart';
import 'signed_message.dart';

/// Injected. Returns true only if [signature] is valid for [message].
typedef SignatureVerifier =
    Future<bool> Function(Uint8List message, Uint8List signature);

/// Injected, optional. Should throw if a rule is invalid. In the app this is
/// wired to the T1.3 loader/validator.
typedef RuleValidator = void Function(Map<String, dynamic> ruleJson);

class BundleVerifier {
  BundleVerifier({
    required SignatureVerifier verifySignature,
    required int engineVersion,
    RuleValidator? validateRule,
  }) : _verifySignature = verifySignature,
       _engineVersion = engineVersion,
       _validateRule = validateRule;

  final SignatureVerifier _verifySignature;
  final int _engineVersion;
  final RuleValidator? _validateRule;

  /// Opens an envelope. Throws [BundleException] on any failure (fail closed).
  /// [minAcceptedVersion] is the highest bundle_version ever accepted.
  Future<RulesBundle> open(
    Uint8List envelopeBytes, {
    required int minAcceptedVersion,
  }) async {
    final envelope = _unwrapEnvelope(envelopeBytes);

    // 1. Signature over the exact bytes. Nothing is parsed before this passes.
    if (!await _signatureIsValid(envelope.payload, envelope.signature)) {
      throw BundleException(
        BundleFailure.signatureInvalid,
        'The bundle signature is not valid.',
      );
    }

    // 2. Only now do we look inside the payload.
    final body = _parsePayload(envelope.payload);

    // 3. Schema.
    if (_field<int>(body, 'format') != 1) {
      throw BundleException(
        BundleFailure.malformed,
        'Unsupported bundle format.',
      );
    }
    final bundleVersion = _field<int>(body, 'bundle_version');
    final issuedAt = DateTime.tryParse(_field<String>(body, 'issued_at'));
    if (issuedAt == null) {
      throw BundleException(
        BundleFailure.malformed,
        'Field "issued_at" is not a date.',
      );
    }

    // 4. Downgrade. Equal is fine (re-loading the cache); lower is not.
    if (bundleVersion < minAcceptedVersion) {
      throw BundleException(
        BundleFailure.downgrade,
        'Bundle $bundleVersion is older than accepted $minAcceptedVersion.',
      );
    }

    // 5. Per-rule checks.
    final rules = <BundleRule>[];
    final skipped = <BundleRule>[];
    final seen = <String>{};

    for (final raw in _field<List<dynamic>>(body, 'rules')) {
      if (raw is! Map<String, dynamic>) {
        throw BundleException(
          BundleFailure.malformed,
          'A rule entry is not an object.',
        );
      }
      final rule = BundleRule(
        institution: _field<String>(raw, 'institution'),
        ruleVersion: _field<int>(raw, 'rule_version'),
        engineMin: _field<int>(raw, 'engine_min'),
        json: raw,
      );

      // A bundle may hold several versions per institution (see section 5),
      // but never the same (institution, version) twice.
      if (!seen.add('${rule.institution}@${rule.ruleVersion}')) {
        throw BundleException(
          BundleFailure.malformed,
          'Duplicate rule ${rule.institution} v${rule.ruleVersion}.',
        );
      }

      // Too new for this engine: skip the rule, not the whole bundle.
      if (rule.engineMin > _engineVersion) {
        skipped.add(rule);
        continue;
      }

      _checkRule(rule);
      rules.add(rule);
    }

    return RulesBundle(
      bundleVersion: bundleVersion,
      issuedAt: issuedAt,
      rules: rules,
      skipped: skipped,
    );
  }

  // --- helpers -------------------------------------------------------------

  static ({Uint8List payload, Uint8List signature}) _unwrapEnvelope(
    Uint8List bytes,
  ) {
    try {
      final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return (
        payload: base64Decode(map['payload'] as String),
        signature: base64Decode(map['signature'] as String),
      );
    } on Object {
      // Anything wrong with untrusted input means "refuse", never "crash".
      throw BundleException(
        BundleFailure.malformed,
        'The bundle envelope could not be read.',
      );
    }
  }

  Future<bool> _signatureIsValid(Uint8List payload, Uint8List signature) async {
    try {
      return await _verifySignature(bundleSignedMessage(payload), signature);
    } on Object {
      return false; // a verifier that throws counts as "invalid"
    }
  }

  static Map<String, dynamic> _parsePayload(Uint8List payload) {
    try {
      return jsonDecode(utf8.decode(payload)) as Map<String, dynamic>;
    } on Object {
      throw BundleException(
        BundleFailure.malformed,
        'The signed payload is not valid JSON.',
      );
    }
  }

  static T _field<T>(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is T) return value;
    throw BundleException(
      BundleFailure.malformed,
      'Field "$key" is missing or has the wrong type.',
    );
  }

  void _checkRule(BundleRule rule) {
    final validate = _validateRule;
    if (validate == null) return;
    try {
      validate(rule.json);
    } on Object {
      throw BundleException(
        BundleFailure.invalidRule,
        'Rule "${rule.institution}" failed validation.',
      );
    }
  }
}
