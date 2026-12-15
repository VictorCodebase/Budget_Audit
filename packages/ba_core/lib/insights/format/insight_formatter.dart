import 'dart:convert';

import '../insight_engine.dart';

enum InsightCopyShape { one, two, many }

class InsightCopyVariant {
  final String headline;
  final String supportingLine;
  final String actionLabel;

  const InsightCopyVariant({
    required this.headline,
    required this.supportingLine,
    required this.actionLabel,
  });
}

class InsightTemplateException implements Exception {
  final String message;

  const InsightTemplateException(this.message);

  @override
  String toString() => 'InsightTemplateException: $message';
}

class InsightTemplatePack {
  final Map<InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>
  templates;

  const InsightTemplatePack(this.templates);

  factory InsightTemplatePack.decode(String source) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const InsightTemplateException('Insight copy must be valid JSON');
    }
    if (decoded is! Map) {
      throw const InsightTemplateException(
        'Insight copy must be a JSON object',
      );
    }
    return InsightTemplatePack.fromJson(Map<String, dynamic>.from(decoded));
  }

  factory InsightTemplatePack.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const InsightTemplateException('Unsupported insight copy version');
    }
    final rawTemplates = json['templates'];
    if (rawTemplates is! Map) {
      throw const InsightTemplateException('templates must be an object');
    }
    final templates =
        <InsightKind, Map<InsightCopyShape, List<InsightCopyVariant>>>{};
    for (final kind in InsightKind.values) {
      final rawKind = rawTemplates[kind.name];
      if (rawKind is! Map) {
        throw InsightTemplateException('Missing templates for ${kind.name}');
      }
      final byShape = <InsightCopyShape, List<InsightCopyVariant>>{};
      for (final shape in InsightCopyShape.values) {
        final rawVariants = rawKind[shape.name];
        if (rawVariants is! List) {
          throw InsightTemplateException(
            'Missing ${shape.name} templates for ${kind.name}',
          );
        }
        byShape[shape] = rawVariants
            .map((raw) {
              if (raw is! Map) {
                throw InsightTemplateException(
                  '${kind.name}.${shape.name} variant must be an object',
                );
              }
              final variant = Map<String, dynamic>.from(raw);
              final headline = variant['headline'];
              final supportingLine = variant['supporting_line'];
              final actionLabel = variant['action_label'];
              if (headline is! String ||
                  supportingLine is! String ||
                  actionLabel is! String) {
                throw InsightTemplateException(
                  '${kind.name}.${shape.name} needs headline, supporting_line '
                  'and action_label strings',
                );
              }
              return InsightCopyVariant(
                headline: headline,
                supportingLine: supportingLine,
                actionLabel: actionLabel,
              );
            })
            .toList(growable: false);
      }
      templates[kind] = Map.unmodifiable(byShape);
    }

    final pack = InsightTemplatePack(Map.unmodifiable(templates));
    final errors = pack.validate();
    if (errors.isNotEmpty) {
      throw InsightTemplateException(errors.join('; '));
    }
    return pack;
  }

  List<String> validate() {
    final errors = <String>[];
    for (final kind in InsightKind.values) {
      final byShape = templates[kind];
      if (byShape == null) {
        errors.add('Missing templates for ${kind.name}');
        continue;
      }
      for (final shape in InsightCopyShape.values) {
        final variants = byShape[shape];
        if (variants == null) {
          errors.add('Missing ${shape.name} templates for ${kind.name}');
          continue;
        }
        if (variants.length < 3 || variants.length > 4) {
          errors.add('${kind.name}.${shape.name} needs three or four variants');
        }
        for (var index = 0; index < variants.length; index++) {
          final variant = variants[index];
          final prefix = '${kind.name}.${shape.name}[$index]';
          if (variant.headline.length > InsightCopyLimits.headline) {
            errors.add('$prefix headline exceeds the length limit');
          }
          if (variant.supportingLine.length >
              InsightCopyLimits.supportingLine) {
            errors.add('$prefix supporting line exceeds the length limit');
          }
          if (variant.actionLabel.length > InsightCopyLimits.actionLabel) {
            errors.add('$prefix action label exceeds the length limit');
          }
          for (final text in [
            variant.headline,
            variant.supportingLine,
            variant.actionLabel,
          ]) {
            final vocabularyErrors = _lintVocabulary(text);
            errors.addAll(vocabularyErrors.map((error) => '$prefix $error'));
          }
        }
      }
    }
    return errors;
  }

  static List<String> _lintVocabulary(String text) {
    const bannedWords = [
      'account',
      'audit',
      'batch',
      'diagnostics',
      'envelope',
      'ledger',
      'vault',
      'participant',
      'template',
      'owner',
      'overspent',
      'overspend',
      'irresponsible',
      'careless',
      'wasteful',
      'waste',
      'bad',
      'failure',
      'failed',
      'should have',
      'you spent too much',
      'safe burn',
      'good buffer',
      'target met',
      'allocations committed',
      'post-audit clean',
      'reallocate',
      'micro-spends',
      'small and often',
    ];
    final errors = <String>[];
    for (final word in bannedWords) {
      if (RegExp(
        '\\b${RegExp.escape(word)}\\b',
        caseSensitive: false,
      ).hasMatch(text)) {
        errors.add('contains banned or shaming wording "$word"');
      }
    }
    return errors;
  }
}

class FormattedInsight {
  final String headline;
  final String supportingLine;
  final String actionLabel;
  final InsightTarget target;

  const FormattedInsight({
    required this.headline,
    required this.supportingLine,
    required this.actionLabel,
    required this.target,
  });
}

class InsightCopyLimits {
  static const int headline = 60;
  static const int supportingLine = 100;
  static const int actionLabel = 24;
}

class InsightFormatter {
  const InsightFormatter();

  FormattedInsight format({
    required Insight insight,
    required InsightTemplatePack pack,
    required String currencyCode,
  }) {
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode');
    }
    final shape = insight.extraCount == 0
        ? InsightCopyShape.one
        : insight.extraCount == 1
        ? InsightCopyShape.two
        : InsightCopyShape.many;
    final variants = pack.templates[insight.kind]?[shape];
    if (variants == null || variants.isEmpty) {
      throw const InsightTemplateException('No matching insight template');
    }
    final variant = variants[_variantIndex(insight, variants.length)];
    final facts = insight.facts;
    final values = <String, String>{
      'categoryName': facts.categoryName,
      'period': _formatPeriod(facts.period),
      'impact': _formatMoney(insight.impactMinor, currencyCode),
      'currentSpend': _formatMoney(facts.currentSpendMinor, currencyCode),
      'budget': _formatMoney(facts.budgetMinor, currencyCode),
      'extraCount': insight.extraCount.toString(),
    };
    if (facts.projectedSpendMinor != null) {
      values['projectedSpend'] = _formatMoney(
        facts.projectedSpendMinor!,
        currencyCode,
      );
    }
    if (facts.previousSpendMinor != null) {
      values['previousSpend'] = _formatMoney(
        facts.previousSpendMinor!,
        currencyCode,
      );
    }
    if (facts.changeMinor != null) {
      values['change'] = _formatMoney(facts.changeMinor!.abs(), currencyCode);
    }
    if (facts.topVendorName != null) {
      values['topVendorName'] = facts.topVendorName!;
    } else {
      values['topVendorName'] = 'the vendor list';
    }
    final formatted = FormattedInsight(
      headline: _interpolate(variant.headline, values),
      supportingLine: _interpolate(variant.supportingLine, values),
      actionLabel: _interpolate(variant.actionLabel, values),
      target: insight.target,
    );
    if (formatted.headline.length > InsightCopyLimits.headline ||
        formatted.supportingLine.length > InsightCopyLimits.supportingLine ||
        formatted.actionLabel.length > InsightCopyLimits.actionLabel) {
      throw const InsightTemplateException(
        'Formatted insight exceeds a copy length limit',
      );
    }
    return formatted;
  }

  int _variantIndex(Insight insight, int count) {
    var hash = 0x811c9dc5;
    final input = '${insight.kind.name}|${insight.subjectId}';
    for (final codeUnit in input.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0x7fffffff;
    }
    final period = insight.facts.period.split('-');
    if (period.length != 2) {
      throw InsightTemplateException(
        'Invalid insight period "${insight.facts.period}"',
      );
    }
    final year = int.tryParse(period[0]);
    final month = int.tryParse(period[1]);
    if (year == null || month == null || month < 1 || month > 12) {
      throw InsightTemplateException(
        'Invalid insight period "${insight.facts.period}"',
      );
    }
    final periodOrdinal = year * 12 + month - 1;
    return (hash + periodOrdinal) % count;
  }

  String _interpolate(String template, Map<String, String> values) {
    final result = template.replaceAllMapped(
      RegExp(r'\{([A-Za-z][A-Za-z0-9]*)\}'),
      (match) {
        final key = match.group(1)!;
        final value = values[key];
        if (value == null) {
          throw InsightTemplateException(
            'Template requires unavailable fact "$key"',
          );
        }
        return value;
      },
    );
    if (RegExp(r'[{}]').hasMatch(result)) {
      throw const InsightTemplateException(
        'Template has an invalid placeholder',
      );
    }
    return result;
  }

  String _formatPeriod(String period) {
    final parts = period.split('-');
    if (parts.length != 2) {
      throw InsightTemplateException('Invalid insight period "$period"');
    }
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[0]);
    if (month == null || month < 1 || month > 12 || year == null) {
      throw InsightTemplateException('Invalid insight period "$period"');
    }
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[month - 1]} $year';
  }

  String _formatMoney(int minor, String currencyCode) {
    final absolute = minor.abs();
    final units = absolute ~/ 100;
    final fraction = absolute % 100;
    final digits = units.toString();
    final grouped = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        grouped.write(',');
      }
      grouped.write(digits[index]);
    }
    final amount = fraction == 0
        ? grouped.toString()
        : '$grouped.${fraction.toString().padLeft(2, '0')}';
    return '${minor < 0 ? '-' : ''}$currencyCode $amount';
  }
}
