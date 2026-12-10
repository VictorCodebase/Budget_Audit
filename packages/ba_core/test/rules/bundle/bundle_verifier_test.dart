import 'dart:convert';
import 'dart:typed_data';

import 'package:ba_core/rules/bundle/bundle.dart'; // adjust if you use a barrel
import 'package:test/test.dart';

// --- test doubles ----------------------------------------------------------

Uint8List fakeSign(Uint8List message) =>
    Uint8List.fromList([...utf8.encode('fake-sig:'), ...message]);

bool bytesEqual(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<bool> fakeVerify(Uint8List message, Uint8List signature) async =>
    bytesEqual(fakeSign(message), signature);

// --- builders --------------------------------------------------------------

Map<String, dynamic> rule(
  String institution, {
  int ruleVersion = 1,
  int engineMin = 1,
}) => {
  'institution': institution,
  'rule_version': ruleVersion,
  'engine_min': engineMin,
};

Uint8List payloadOf({
  int bundleVersion = 5,
  List<Map<String, dynamic>>? rules,
}) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'format': 1,
      'bundle_version': bundleVersion,
      'issued_at': '2026-12-01T00:00:00Z',
      'rules': rules ?? [rule('mpesa'), rule('equity')],
    }),
  ),
);

Uint8List envelope(Uint8List payload, Uint8List signature) =>
    Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'payload': base64Encode(payload),
          'signature': base64Encode(signature),
        }),
      ),
    );

Uint8List signedEnvelope(Uint8List payload) =>
    envelope(payload, fakeSign(bundleSignedMessage(payload)));

BundleVerifier makeVerifier({RuleValidator? validateRule}) => BundleVerifier(
  verifySignature: fakeVerify,
  engineVersion: 1,
  validateRule: validateRule,
);

Future<void> expectFailure(Future<Object?> result, BundleFailure expected) =>
    expectLater(
      result,
      throwsA(
        isA<BundleException>().having((e) => e.failure, 'failure', expected),
      ),
    );

// --- tests -----------------------------------------------------------------

void main() {
  group('BundleVerifier', () {
    test('opens a correctly signed bundle', () async {
      final bundle = await makeVerifier().open(
        signedEnvelope(payloadOf()),
        minAcceptedVersion: 0,
      );
      expect(bundle.bundleVersion, 5);
      expect(bundle.rules.map((r) => r.institution), ['mpesa', 'equity']);
      expect(bundle.skipped, isEmpty);
    });

    test('rejects a tampered payload', () async {
      final payload = payloadOf();
      final signature = fakeSign(bundleSignedMessage(payload));
      final tampered = Uint8List.fromList(payload)..[10] ^= 1;
      await expectFailure(
        makeVerifier().open(
          envelope(tampered, signature),
          minAcceptedVersion: 0,
        ),
        BundleFailure.signatureInvalid,
      );
    });

    test('rejects a tampered signature', () async {
      final payload = payloadOf();
      final signature = fakeSign(bundleSignedMessage(payload))..[0] ^= 1;
      await expectFailure(
        makeVerifier().open(
          envelope(payload, signature),
          minAcceptedVersion: 0,
        ),
        BundleFailure.signatureInvalid,
      );
    });

    test('rejects a downgrade but accepts the same version', () async {
      final env = signedEnvelope(payloadOf(bundleVersion: 5));
      await expectFailure(
        makeVerifier().open(env, minAcceptedVersion: 6),
        BundleFailure.downgrade,
      );
      final same = await makeVerifier().open(env, minAcceptedVersion: 5);
      expect(same.bundleVersion, 5);
    });

    test('skips a rule whose engine_min is too high, keeps the rest', () async {
      final env = signedEnvelope(
        payloadOf(rules: [rule('mpesa'), rule('futurebank', engineMin: 99)]),
      );
      final bundle = await makeVerifier().open(env, minAcceptedVersion: 0);
      expect(bundle.rules.map((r) => r.institution), ['mpesa']);
      expect(bundle.skipped.map((r) => r.institution), ['futurebank']);
    });

    test('rejects malformed JSON even when the signature is valid', () async {
      final payload = Uint8List.fromList(utf8.encode('not json'));
      await expectFailure(
        makeVerifier().open(signedEnvelope(payload), minAcceptedVersion: 0),
        BundleFailure.malformed,
      );
    });

    test('rejects garbage envelopes without crashing', () async {
      await expectFailure(
        makeVerifier().open(
          Uint8List.fromList([1, 2, 3]),
          minAcceptedVersion: 0,
        ),
        BundleFailure.malformed,
      );
    });

    test('rejects the whole bundle when a rule fails validation', () async {
      final verifier = makeVerifier(
        validateRule: (json) {
          if (json['institution'] == 'equity') {
            throw const FormatException('bad');
          }
        },
      );
      await expectFailure(
        verifier.open(signedEnvelope(payloadOf()), minAcceptedVersion: 0),
        BundleFailure.invalidRule,
      );
    });

    test('rejects duplicate (institution, rule_version) pairs', () async {
      final env = signedEnvelope(
        payloadOf(rules: [rule('mpesa'), rule('mpesa')]),
      );
      await expectFailure(
        makeVerifier().open(env, minAcceptedVersion: 0),
        BundleFailure.malformed,
      );
    });

    test('allows several versions of one institution', () async {
      final env = signedEnvelope(
        payloadOf(
          rules: [rule('mpesa', ruleVersion: 2), rule('mpesa', ruleVersion: 1)],
        ),
      );
      final bundle = await makeVerifier().open(env, minAcceptedVersion: 0);
      expect(bundle.rules.length, 2);
    });
  });
}
