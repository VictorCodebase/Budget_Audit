import 'dart:io';

import 'package:ba_data/ba_data.dart';
import 'package:budget_audit/v2/app/v1_cutover.dart';
import 'package:budget_audit/v2/services/setup/setup_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);
  late AppDatabase destination;
  late SetupService setup;
  late Directory supportDirectory;

  setUp(() async {
    destination = AppDatabase();
    setup = SetupService(destination);
    supportDirectory = Directory.systemTemp.createTempSync('ba_v1_cutover');
  });

  tearDown(() async {
    await destination.close();
    supportDirectory.deleteSync(recursive: true);
  });

  test('does not migrate or back up when there is no V1 database', () async {
    final cutover = V1Cutover(
      applicationSupportDirectory: supportDirectory.path,
      destination: destination,
      setup: setup,
    );

    expect(await cutover.run(), isNull);
    expect(await setup.loadProgress(), isNull);
    expect(supportDirectory.listSync(), isEmpty);
  });

  test(
    'recovers migrated onboarding progress from migration metadata',
    () async {
      await destination
          .into(destination.meta)
          .insert(MetaCompanion.insert(key: 'v1_migrated', value: 'true'));
      await destination
          .into(destination.meta)
          .insert(
            MetaCompanion.insert(key: 'v1_migration_has_data', value: 'true'),
          );

      final cutover = V1Cutover(
        applicationSupportDirectory: supportDirectory.path,
        destination: destination,
        setup: setup,
      );

      expect(await cutover.run(), isNull);
      final progress = await setup.loadProgress();
      expect(progress?.stepId, 'welcome');
      expect(progress?.localComplete, isTrue);
      expect(progress?.migrated, isTrue);
    },
  );
}
