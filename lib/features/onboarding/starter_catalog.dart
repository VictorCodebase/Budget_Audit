import 'budget_split.dart';

/// Suggested starting categories. These are suggestions the user edits on the
/// categories step, not stored defaults.
class StarterGroupDef {
  const StarterGroupDef(this.name, this.bucket, this.categories);
  final String name;
  final SplitBucket bucket;
  final List<String> categories;
}

const List<StarterGroupDef> starterGroups = [
  StarterGroupDef('Housing and utilities', SplitBucket.needs, [
    'Rent',
    'Electricity',
    'Water',
    'Internet',
  ]),
  StarterGroupDef('Food', SplitBucket.needs, ['Groceries', 'Eating out']),
  StarterGroupDef('Transport', SplitBucket.needs, ['Matatu and Uber', 'Fuel']),
  StarterGroupDef('Communication', SplitBucket.needs, ['Airtime and data']),
  StarterGroupDef('Personal care', SplitBucket.wants, ['Grooming']),
  StarterGroupDef('Fun', SplitBucket.wants, ['Entertainment', 'Subscriptions']),
];

/// Saving categories (`is_saving`). Reported as Set aside, never as Spent.
const List<String> starterSetAside = ['Emergency fund', 'Savings'];
