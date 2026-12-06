/// Pure helpers for the "Split a monthly total" starting shape.
library;

/// The three 50/30/20 buckets.
enum SplitBucket {
  needs(50),
  wants(30),
  savings(20);

  const SplitBucket(this.weight);
  final int weight;
}

/// Splits [total] (whole currency units) across the buckets that actually have
/// categories, keeping the 50/30/20 ratio between them, then evenly inside each
/// bucket. Empty buckets give their share back proportionally. The result
/// always sums to [total] exactly. Returns an empty map when there is nothing
/// to allocate.
Map<String, int> splitTotal({
  required int total,
  required Map<SplitBucket, List<String>> categoriesByBucket,
}) {
  final active = SplitBucket.values
      .where((b) => (categoriesByBucket[b] ?? const <String>[]).isNotEmpty)
      .toList();
  if (active.isEmpty || total <= 0) return {};

  final weightSum = active.fold<int>(0, (s, b) => s + b.weight);
  final shares = <SplitBucket, int>{};
  final remainders = <SplitBucket, int>{};
  var assigned = 0;
  for (final b in active) {
    final raw = total * b.weight;
    shares[b] = raw ~/ weightSum;
    remainders[b] = raw % weightSum;
    assigned += shares[b]!;
  }

  // Hand the leftover units to the largest remainders (ties: heavier bucket).
  var left = total - assigned;
  final order = [...active]
    ..sort((a, b) {
      final c = remainders[b]!.compareTo(remainders[a]!);
      return c != 0 ? c : b.weight.compareTo(a.weight);
    });
  for (var i = 0; left > 0; i++, left--) {
    final b = order[i % order.length];
    shares[b] = shares[b]! + 1;
  }

  final result = <String, int>{};
  for (final b in active) {
    final ids = categoriesByBucket[b]!;
    final base = shares[b]! ~/ ids.length;
    final extra = shares[b]! % ids.length;
    for (var i = 0; i < ids.length; i++) {
      result[ids[i]] = base + (i < extra ? 1 : 0);
    }
  }
  return result;
}
