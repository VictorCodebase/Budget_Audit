/// Contracts between the onboarding feature and the rest of v2.
///
/// Onboarding never talks to Supabase, Drift or the parser directly. The shell
/// (lib/v2/app) wires real implementations in when the services exist:
///  - [BackupSetupPort]    -> T6.2 AuthGateway + T6.4 key hierarchy + T6.6 adopt
///  - [LedgerSetupPort]    -> T2.2 / T2.3 DAOs, in one transaction
///  - [StatementReaderPort]-> T1.5 adapter + T3.2 ImportService (read-only peek)
///
/// A port that is not supplied removes its step from the flow. Nothing is faked.
library;

// ---------------------------------------------------------------------------
// Backup (account + vault keys)
// ---------------------------------------------------------------------------

/// Stages of vault creation, in the order they complete.
enum BackupStage { makeKey, protectKey, saveKeys, linkDevice }

enum BackupFailure {
  offline,
  invalidCode,
  expiredCode,
  tooManyRequests,
  unknown,
}

class BackupSetupException implements Exception {
  const BackupSetupException(this.failure);
  final BackupFailure failure;
}

abstract interface class BackupSetupPort {
  /// Sends a one-time code to [email]. Throws [BackupSetupException].
  Future<void> sendEmailCode(String email);

  /// Verifies the code and signs in. Throws [BackupSetupException].
  Future<void> verifyEmailCode({required String email, required String code});

  /// Generates the 12-word phrase locally. Must not persist it.
  Future<List<String>> generateRecoveryPhrase();

  /// Creates the DEK, wraps it with the password and the phrase, uploads the
  /// wrapped keys and registers this device. Emits each stage as it
  /// *completes*. Throws [BackupSetupException] on failure. Must be safe to
  /// call again after a failure.
  Stream<BackupStage> createVault({
    required String password,
    required List<String> recoveryPhrase,
  });
}

// ---------------------------------------------------------------------------
// Ledger (categories + first budget)
// ---------------------------------------------------------------------------

class StarterGroup {
  const StarterGroup({
    required this.id,
    required this.name,
    required this.sort,
  });
  final String id;
  final String name;
  final int sort;
}

class StarterCategory {
  const StarterCategory({
    required this.id,
    required this.name,
    required this.isSaving,
    this.groupId,
  });
  final String id;
  final String name;
  final bool isSaving;
  final String? groupId;
}

class StarterBudgetLine {
  const StarterBudgetLine({
    required this.categoryId,
    required this.amountMinor,
  });
  final String categoryId;
  final int amountMinor;
}

/// Everything onboarding creates, with ids already assigned (UUID v4), so a
/// retry after a failure is idempotent. Implementations write it atomically
/// and set the onboarding-complete flag in `meta`.
class StarterLedger {
  const StarterLedger({
    required this.groups,
    required this.categories,
    required this.budgetId,
    required this.budgetName,
    required this.period,
    required this.effectiveFrom,
    required this.lines,
  });
  final List<StarterGroup> groups;
  final List<StarterCategory> categories;
  final String budgetId;
  final String budgetName;
  final String period;

  /// UTC, first day of the current month.
  final DateTime effectiveFrom;
  final List<StarterBudgetLine> lines;
}

abstract interface class LedgerSetupPort {
  Future<void> createStarterLedger(StarterLedger ledger);
}

// ---------------------------------------------------------------------------
// Statement (read-only peek, nothing is saved)
// ---------------------------------------------------------------------------

enum StatementCheck { balancesMatch, totalsMatch, unchecked }

class StatementSource {
  const StatementSource({required this.name, required this.path});
  final String name;
  final String path;
}

class StatementPeek {
  const StatementPeek({
    required this.paymentCount,
    required this.check,
    this.from,
    this.to,
  });
  final int paymentCount;
  final StatementCheck check;
  final DateTime? from;
  final DateTime? to;
}

/// Carries a message that is already safe to show to the user.
class StatementReadException implements Exception {
  const StatementReadException(this.message);
  final String message;
}

abstract interface class StatementReaderPort {
  /// Opens the system file picker. Null when the user cancels.
  Future<StatementSource?> pickFile();

  /// Parses and reconciles without saving. Throws [StatementReadException].
  Future<StatementPeek> read(StatementSource source);
}

// ---------------------------------------------------------------------------
// Outcome
// ---------------------------------------------------------------------------

/// Handed to the shell when onboarding finishes. When [statement] is set the
/// shell should open Import with that file so the user can sort the payments.
class OnboardingResult {
  const OnboardingResult({this.statement});
  final StatementSource? statement;
}
