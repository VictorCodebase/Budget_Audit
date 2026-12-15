class BundleRule {
  const BundleRule({
    required this.institution,
    required this.ruleVersion,
    required this.engineMin,
    required this.json,
  });

  final String institution;
  final int ruleVersion;
  final int engineMin;
  final Map<String, dynamic> json;

}

class RulesBundle {
  const RulesBundle ({
      required this.bundleVersion,
      required this.issuedAt,
      required this.rules,
      required this.skipped,
  });

  final int bundleVersion;
  final DateTime issuedAt;

  final List<BundleRule> rules; // all the rules the engine can run
  final List<BundleRule> skipped; // al rules requiring a higher engine (reporting)
  
}