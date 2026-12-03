import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import 'budget_split.dart';
import 'onboarding_ports.dart';
import 'password_strength.dart';
import 'starter_catalog.dart';

enum OnboardingStep {
  welcome,
  backupChoice,
  email,
  password,
  recoveryPhrase,
  securing,
  categories,
  budget,
  statement,
  done,
}

enum BackupChoice { setUpNow, maybeLater }

enum EmailPhase { entering, codeSent }

enum BudgetMode { manual, split }

/// A group (or the Set aside block) shown on the categories step.
class CategorySection {
  const CategorySection({
    required this.key,
    required this.name,
    required this.bucket,
    this.groupId,
    this.blurb,
  });
  final String key;
  final String name;
  final SplitBucket bucket;

  /// Null for Set aside: saving categories carry `is_saving`, not a group.
  final String? groupId;
  final String? blurb;
  bool get isSetAside => groupId == null;
}

class CategoryDraft {
  CategoryDraft({
    required this.id,
    required this.name,
    required this.sectionKey,
    required this.isSaving,
    this.custom = false,
    this.selected = true,
  });
  final String id;
  final String name;
  final String sectionKey;
  final bool isSaving;
  final bool custom;
  bool selected;
}

const int _codeLength = 6;
const String _setAsideKey = 'set-aside';

class OnboardingViewModel extends ChangeNotifier {
  OnboardingViewModel({
    required LedgerSetupPort ledger,
    BackupSetupPort? backup,
    StatementReaderPort? statements,
    DateTime Function()? now,
    Duration settleDelay = const Duration(milliseconds: 700),
    Duration resendCooldown = const Duration(seconds: 60),
  }) : _ledger = ledger,
       _backup = backup,
       _statements = statements,
       _now = now ?? DateTime.now,
       _settleDelay = settleDelay,
       _resendCooldown = resendCooldown {
    _buildCatalog();
  }

  final LedgerSetupPort _ledger;
  final BackupSetupPort? _backup;
  final StatementReaderPort? _statements;
  final DateTime Function() _now;
  final Duration _settleDelay;
  final Duration _resendCooldown;
  final Logger _log = Logger('OnboardingViewModel');
  static const Uuid _uuid = Uuid();

  bool _disposed = false;

  // ------------------------------------------------------------------ flow

  OnboardingStep _step = OnboardingStep.welcome;
  OnboardingStep get step => _step;

  BackupChoice _choice = BackupChoice.setUpNow;
  BackupChoice get backupChoice => _choice;
  bool get backupAvailable => _backup != null;
  bool get _wantsBackup => _backup != null && _choice == BackupChoice.setUpNow;

  /// Every step the user will pass through given the choices so far.
  List<OnboardingStep> get path => [
    OnboardingStep.welcome,
    if (_backup != null) OnboardingStep.backupChoice,
    if (_wantsBackup) ...[
      OnboardingStep.email,
      OnboardingStep.password,
      OnboardingStep.recoveryPhrase,
      OnboardingStep.securing,
    ],
    OnboardingStep.categories,
    OnboardingStep.budget,
    if (_statements != null) OnboardingStep.statement,
    OnboardingStep.done,
  ];

  List<OnboardingStep> get _counted => path
      .where((s) => s != OnboardingStep.welcome && s != OnboardingStep.done)
      .toList();

  /// 1-based position among the counted steps, 0 for welcome and done.
  int get stepNumber => _counted.indexOf(_step) + 1;
  int get stepTotal => _counted.length;

  bool get canGoBack => switch (_step) {
    OnboardingStep.welcome ||
    OnboardingStep.done ||
    OnboardingStep.statement => false, // statement: the ledger is already saved
    OnboardingStep.securing => _securingFailed,
    OnboardingStep.categories => !_vaultCreated,
    _ => true,
  };

  void _goTo(OnboardingStep step) {
    _step = step;
    _error = null;
    if (step == OnboardingStep.budget) _recomputeSplit();
    _notify();
    if (step == OnboardingStep.securing) unawaited(_runSecuring());
  }

  void _advance() {
    final p = path;
    final i = p.indexOf(_step);
    if (i >= 0 && i < p.length - 1) _goTo(p[i + 1]);
  }

  void next() => _advance();

  void back() {
    if (_step == OnboardingStep.email && _emailPhase == EmailPhase.codeSent) {
      changeEmail();
      return;
    }
    if (!canGoBack) return;
    if (_step == OnboardingStep.recoveryPhrase) _phrase = const [];
    final p = path;
    final i = p.indexOf(_step);
    if (i > 0) _goTo(p[i - 1]);
  }

  /// For the platform back button. True when it was handled.
  bool handleSystemBack() {
    final inCodePhase =
        _step == OnboardingStep.email && _emailPhase == EmailPhase.codeSent;
    if (!inCodePhase && !canGoBack) return false;
    back();
    return true;
  }

  // ----------------------------------------------------------- shared state

  bool _busy = false;
  bool get busy => _busy;

  String? _error;
  String? get error => _error;

  void _setBusy(bool v) {
    _busy = v;
    _notify();
  }

  void _setError(String? message) {
    _error = message;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---------------------------------------------------------- backup choice

  void selectBackupChoice(BackupChoice c) {
    _choice = c;
    _notify();
  }

  // ------------------------------------------------------------------ email

  String _email = '';
  String get email => _email;
  EmailPhase _emailPhase = EmailPhase.entering;
  EmailPhase get emailPhase => _emailPhase;
  String _code = '';
  String get code => _code;
  int _resendIn = 0;
  int get resendIn => _resendIn;
  Timer? _cooldown;

  bool get emailValid => _looksLikeEmail(_email);

  static bool _looksLikeEmail(String raw) {
    final v = raw.trim();
    if (v.isEmpty || v.contains(RegExp(r'\s'))) return false;
    final at = v.indexOf('@');
    if (at <= 0 || at != v.lastIndexOf('@')) return false;
    final domain = v.substring(at + 1);
    final dot = domain.lastIndexOf('.');
    return dot > 0 && dot < domain.length - 1;
  }

  void updateEmail(String v) {
    _email = v;
    _error = null;
    _notify();
  }

  Future<void> sendCode() async {
    if (!emailValid || _busy) return;
    _error = null;
    _setBusy(true);
    try {
      await _backup!.sendEmailCode(_email.trim());
      _emailPhase = EmailPhase.codeSent;
      _code = '';
      _startCooldown();
    } catch (e) {
      _log.warning('sendEmailCode failed (${e.runtimeType})');
      _error = _backupMessage(e);
    } finally {
      _setBusy(false);
    }
  }

  void updateCode(String v) {
    _code = v.replaceAll(RegExp(r'[^0-9]'), '');
    _error = null;
    _notify();
    if (_code.length == _codeLength) unawaited(verifyCode());
  }

  Future<void> verifyCode() async {
    if (_code.length != _codeLength || _busy) return;
    _error = null;
    _setBusy(true);
    try {
      await _backup!.verifyEmailCode(email: _email.trim(), code: _code);
      _cooldown?.cancel();
      _code = '';
      _goTo(OnboardingStep.password);
    } catch (e) {
      _log.warning('verifyEmailCode failed (${e.runtimeType})');
      _error = _backupMessage(e);
    } finally {
      _setBusy(false);
    }
  }

  Future<void> resendCode() async {
    if (_resendIn > 0 || _busy) return;
    await sendCode();
  }

  void changeEmail() {
    _cooldown?.cancel();
    _resendIn = 0;
    _code = '';
    _emailPhase = EmailPhase.entering;
    _error = null;
    _notify();
  }

  void _startCooldown() {
    _cooldown?.cancel();
    _resendIn = _resendCooldown.inSeconds;
    if (_resendIn <= 0) return;
    _cooldown = Timer.periodic(const Duration(seconds: 1), (t) {
      _resendIn = math.max(0, _resendIn - 1);
      if (_resendIn == 0) t.cancel();
      _notify();
    });
  }

  // --------------------------------------------------------------- password
  // Kept in memory only for as long as the vault needs them, then cleared.

  String _password = '';
  String get password => _password;
  String _confirm = '';
  String get confirm => _confirm;

  PasswordStrength get passwordStrength => PasswordStrength.of(_password);
  bool get passwordsMatch => _password == _confirm;
  bool get showMismatch => _confirm.isNotEmpty && !passwordsMatch;
  bool get canContinuePassword =>
      passwordStrength.acceptable && _confirm.isNotEmpty && passwordsMatch;

  void updatePassword(String v) {
    _password = v;
    _error = null;
    _notify();
  }

  void updateConfirm(String v) {
    _confirm = v;
    _error = null;
    _notify();
  }

  Future<void> continueFromPassword() async {
    if (!canContinuePassword || _busy) return;
    _setBusy(true);
    try {
      _phrase = List.unmodifiable(await _backup!.generateRecoveryPhrase());
      _goTo(OnboardingStep.recoveryPhrase);
    } catch (e) {
      _log.warning('generateRecoveryPhrase failed (${e.runtimeType})');
      _error = 'I couldn’t make your recovery phrase. Please try again.';
    } finally {
      _setBusy(false);
    }
  }

  // --------------------------------------------------------- recovery phrase

  List<String> _phrase = const [];
  List<String> get phrase => _phrase;

  void acknowledgePhrase() => _goTo(OnboardingStep.securing);

  // --------------------------------------------------------------- securing

  int _stagesDone = 0;
  int get stagesDone => _stagesDone;
  bool _securingFailed = false;
  bool get securingFailed => _securingFailed;
  bool _vaultCreated = false;
  bool get vaultCreated => _vaultCreated;

  Future<void> retrySecuring() async {
    if (_securingFailed) await _runSecuring();
  }

  Future<void> _runSecuring() async {
    _securingFailed = false;
    _stagesDone = 0;
    _error = null;
    _notify();
    try {
      await for (final stage in _backup!.createVault(
        password: _password,
        recoveryPhrase: _phrase,
      )) {
        _stagesDone = math.max(_stagesDone, stage.index + 1);
        _notify();
      }
      if (_stagesDone < BackupStage.values.length) {
        throw const BackupSetupException(BackupFailure.unknown);
      }
      _vaultCreated = true;
      _clearSecrets();
      await Future<void>.delayed(_settleDelay);
      if (!_disposed && _step == OnboardingStep.securing) {
        _goTo(OnboardingStep.categories);
      }
    } catch (e) {
      _log.warning('createVault failed (${e.runtimeType})');
      _securingFailed = true;
      _error = _backupMessage(e);
      _notify();
    }
  }

  void _clearSecrets() {
    _password = '';
    _confirm = '';
    _code = '';
    _phrase = const [];
  }

  String _backupMessage(Object e) {
    final failure = e is BackupSetupException
        ? e.failure
        : BackupFailure.unknown;
    return switch (failure) {
      BackupFailure.offline =>
        'I can’t reach the internet right now. Check your connection and try again.',
      BackupFailure.invalidCode =>
        'That code doesn’t match. Check it and try again.',
      BackupFailure.expiredCode => 'That code has expired. Ask for a new one.',
      BackupFailure.tooManyRequests =>
        'Too many tries. Please wait a minute and try again.',
      BackupFailure.unknown => 'Something went wrong. Please try again.',
    };
  }

  // ------------------------------------------------------------- categories

  late final List<CategorySection> sections;
  final List<CategoryDraft> _categories = [];

  void _buildCatalog() {
    final built = <CategorySection>[];
    for (final g in starterGroups) {
      final key = g.name;
      built.add(
        CategorySection(
          key: key,
          name: g.name,
          bucket: g.bucket,
          groupId: _uuid.v4(),
        ),
      );
      for (final c in g.categories) {
        _categories.add(
          CategoryDraft(
            id: _uuid.v4(),
            name: c,
            sectionKey: key,
            isSaving: false,
          ),
        );
      }
    }
    built.add(
      const CategorySection(
        key: _setAsideKey,
        name: 'Set aside',
        bucket: SplitBucket.savings,
        blurb: 'Money you put away. I track it separately from spending.',
      ),
    );
    for (final c in starterSetAside) {
      _categories.add(
        CategoryDraft(
          id: _uuid.v4(),
          name: c,
          sectionKey: _setAsideKey,
          isSaving: true,
        ),
      );
    }
    sections = List.unmodifiable(built);
  }

  List<CategoryDraft> categoriesIn(String sectionKey) =>
      List.unmodifiable(_categories.where((c) => c.sectionKey == sectionKey));

  List<CategoryDraft> get selectedCategories => List.unmodifiable([
    for (final s in sections)
      ..._categories.where((c) => c.sectionKey == s.key && c.selected),
  ]);

  int get selectedCount => _categories.where((c) => c.selected).length;
  bool get canContinueCategories => selectedCount > 0;

  void toggleCategory(String id) {
    final c = _categories.firstWhere((c) => c.id == id);
    c.selected = !c.selected;
    _notify();
  }

  /// Returns a plain-language problem, or null when the category was added.
  String? addCategory(String sectionKey, String rawName) {
    final name = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) return 'Give it a name first.';
    if (name.length > 100) return 'Keep the name under 100 characters.';
    final taken = _categories.any(
      (c) => c.name.toLowerCase() == name.toLowerCase(),
    );
    if (taken) return 'You already have a category called “$name”.';
    final section = sections.firstWhere((s) => s.key == sectionKey);
    _categories.add(
      CategoryDraft(
        id: _uuid.v4(),
        name: name,
        sectionKey: sectionKey,
        isSaving: section.isSetAside,
        custom: true,
      ),
    );
    _notify();
    return null;
  }

  void continueFromCategories() {
    if (canContinueCategories) _goTo(OnboardingStep.budget);
  }

  // ----------------------------------------------------------------- budget

  BudgetMode _mode = BudgetMode.manual;
  BudgetMode get budgetMode => _mode;
  int _baseTotal = 0;
  int get baseTotal => _baseTotal;
  final Map<String, int> _amounts = {}; // whole currency units

  int amountFor(String categoryId) => _amounts[categoryId] ?? 0;

  int get totalAmount =>
      selectedCategories.fold<int>(0, (s, c) => s + amountFor(c.id));
  bool get canSaveBudget => totalAmount > 0;

  void setBudgetMode(BudgetMode m) {
    _mode = m;
    if (m == BudgetMode.split) _recomputeSplit();
    _notify();
  }

  void updateBaseTotal(int v) {
    _baseTotal = v;
    if (_mode == BudgetMode.split) _recomputeSplit();
    _notify();
  }

  /// Editing a row hands control back to the user: split becomes manual and
  /// every other amount stays as it was.
  void updateAmount(String categoryId, int v) {
    _amounts[categoryId] = v;
    _mode = BudgetMode.manual;
    _notify();
  }

  void _recomputeSplit() {
    if (_mode != BudgetMode.split || _baseTotal <= 0) return;
    final byBucket = <SplitBucket, List<String>>{};
    for (final c in selectedCategories) {
      final bucket = sections.firstWhere((s) => s.key == c.sectionKey).bucket;
      byBucket.putIfAbsent(bucket, () => []).add(c.id);
    }
    _amounts
      ..removeWhere((id, _) => selectedCategories.any((c) => c.id == id))
      ..addAll(splitTotal(total: _baseTotal, categoriesByBucket: byBucket));
  }

  /// Saves categories and the first budget in one go.
  Future<void> saveBudget() async {
    if (!canSaveBudget || _busy) return;
    _error = null;
    _setBusy(true);
    try {
      await _ledger.createStarterLedger(_buildLedger());
      _ledgerSaved = true;
      _advance();
    } catch (e) {
      _log.warning('createStarterLedger failed (${e.runtimeType})');
      _error =
          'I couldn’t save your budget just now. Nothing was lost, so you can try again.';
    } finally {
      _setBusy(false);
    }
  }

  bool _ledgerSaved = false;
  bool get ledgerSaved => _ledgerSaved;

  StarterLedger _buildLedger() {
    final chosen = selectedCategories;
    final usedSections = chosen.map((c) => c.sectionKey).toSet();
    final groups = <StarterGroup>[];
    for (final s in sections) {
      if (!s.isSetAside && usedSections.contains(s.key)) {
        groups.add(
          StarterGroup(id: s.groupId!, name: s.name, sort: groups.length),
        );
      }
    }
    final groupIdOf = {for (final s in sections) s.key: s.groupId};
    final now = _now().toUtc();
    return StarterLedger(
      groups: groups,
      categories: [
        for (final c in chosen)
          StarterCategory(
            id: c.id,
            name: c.name,
            isSaving: c.isSaving,
            groupId: c.isSaving ? null : groupIdOf[c.sectionKey],
          ),
      ],
      budgetId: _budgetId,
      budgetName: 'My budget',
      period: 'monthly',
      effectiveFrom: DateTime.utc(now.year, now.month, 1),
      lines: [
        for (final c in chosen)
          if (amountFor(c.id) > 0)
            StarterBudgetLine(
              categoryId: c.id,
              amountMinor: amountFor(c.id) * 100,
            ),
      ],
    );
  }

  final String _budgetId = _uuid.v4();

  // -------------------------------------------------------------- statement

  bool get statementAvailable => _statements != null;
  StatementSource? _statement;
  StatementSource? get statement => _statement;
  StatementPeek? _peek;
  StatementPeek? get peek => _peek;

  Future<void> pickStatement() async {
    if (_busy) return;
    _error = null;
    _setBusy(true);
    try {
      final reader = _statements!;
      final picked = await reader.pickFile();
      if (picked == null) return;
      _statement = picked;
      _peek = null;
      _notify();
      _peek = await reader.read(picked);
    } on StatementReadException catch (e) {
      _statement = null;
      _peek = null;
      _error = e.message;
    } catch (e) {
      _log.warning('statement read failed (${e.runtimeType})');
      _statement = null;
      _peek = null;
      _error = 'I couldn’t read that file. Try a PDF, CSV or OFX statement.';
    } finally {
      _setBusy(false);
    }
  }

  void clearStatement() {
    _statement = null;
    _peek = null;
    _error = null;
    _notify();
  }

  void continueFromStatement() => _goTo(OnboardingStep.done);

  // ------------------------------------------------------------------- done

  /// True once the user explicitly chose to do the backup later.
  bool get choseBackupLater =>
      _backup != null && _choice == BackupChoice.maybeLater;

  OnboardingResult get result =>
      OnboardingResult(statement: _peek != null ? _statement : null);

  @override
  void dispose() {
    _disposed = true;
    _cooldown?.cancel();
    _clearSecrets();
    super.dispose();
  }
}
