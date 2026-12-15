import 'dart:io';

import 'package:ba_data/ba_data.dart';
import 'package:ba_data/migrator/v1_migrator.dart';
import 'package:path/path.dart' as path;

import '../services/setup/setup_service.dart';

class V1Cutover {
  V1Cutover({
    required this.applicationSupportDirectory,
    required this.destination,
    required this.setup,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String applicationSupportDirectory;
  final AppDatabase destination;
  final SetupService setup;
  final DateTime Function() _clock;

  Future<V1MigrationResult?> run() async {
    if (await _metaValue('v1_migrated') == 'true') {
      await _markMigratedSetupIfNeeded();
      return null;
    }

    final sourcePath = V1Migrator.v1DatabasePath(applicationSupportDirectory);
    if (!await File(sourcePath).exists()) return null;

    final migrator = V1Migrator(destination);
    final backupPath = await _nextBackupPath();
    await migrator.createBackup(sourcePath, backupPath);
    await migrator.exportParticipantIncomes(
      sourcePath,
      path.setExtension(backupPath, '.participant_incomes.json'),
    );

    final result = await migrator.migrate(sourcePath);
    if (result.hasUserData) await _markMigratedSetupIfNeeded();
    return result;
  }

  Future<String?> _metaValue(String key) async {
    final row = await (destination.select(
      destination.meta,
    )..where((item) => item.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _markMigratedSetupIfNeeded() async {
    if (await _metaValue('v1_migration_has_data') != 'true') return;
    if (await setup.loadProgress() != null) return;
    await setup.markLocalDone(true);
  }

  Future<String> _nextBackupPath() async {
    final timestamp = _timestamp(_clock().toUtc());
    var suffix = 0;
    while (true) {
      final suffixText = suffix == 0 ? '' : '_$suffix';
      final base = path.join(
        applicationSupportDirectory,
        'budget_audit_v1_backup_$timestamp$suffixText',
      );
      final backupPath = '$base.sqlite';
      final incomesPath = '$base.participant_incomes.json';
      if (!await File(backupPath).exists() &&
          !await File('$backupPath.tmp').exists() &&
          !await File(incomesPath).exists() &&
          !await File('$incomesPath.tmp').exists()) {
        return backupPath;
      }
      suffix++;
    }
  }

  String _timestamp(DateTime value) {
    String twoDigits(int part) => part.toString().padLeft(2, '0');
    String threeDigits(int part) => part.toString().padLeft(3, '0');

    return '${value.year.toString().padLeft(4, '0')}'
        '${twoDigits(value.month)}${twoDigits(value.day)}T'
        '${twoDigits(value.hour)}${twoDigits(value.minute)}'
        '${twoDigits(value.second)}${threeDigits(value.millisecond)}Z';
  }
}
