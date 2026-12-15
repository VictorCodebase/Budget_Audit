import 'dart:convert';
import 'dart:typed_data';

const String bundleSigningContext = 'budget-audit/rules-bundle/v1\n';

Uint8List bundleSignedMessage(Uint8List payload) {
  return Uint8List.fromList([...utf8.encode(bundleSigningContext), ...payload]);
}