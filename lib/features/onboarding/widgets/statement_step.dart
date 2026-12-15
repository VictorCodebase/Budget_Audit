import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_ports.dart';
import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
String _date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Reads a statement without saving anything. Sorting the payments into
/// categories happens in Import, so a first look at spending is not offered
/// here: it needs assigned payments.
class StatementStep extends StatelessWidget {
  const StatementStep({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final peek = vm.peek;
    final reading = vm.busy && vm.statement != null && peek == null;
    return ObStepFrame(
      showBack: false, // the budget is already saved
      primaryLabel: peek != null ? 'Continue' : null,
      onPrimary: peek != null ? vm.continueFromStatement : null,
      secondaryLabel: peek == null ? 'Not now' : null,
      onSecondary: peek == null && !vm.busy ? vm.continueFromStatement : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: curious
          const ObStepHeader(
            title: 'Want to add a statement now?',
            body: 'I’ll read it right here on your device.',
          ),
          const SizedBox(height: ObSpace.lg),
          if (peek != null)
            _ReadCard(
              source: vm.statement!,
              peek: peek,
              onChange: vm.pickStatement,
            )
          else
            _Dropzone(
              reading: reading,
              fileName: vm.statement?.name,
              onTap: vm.busy ? null : vm.pickStatement,
            ),
          if (vm.error != null) ...[
            const SizedBox(height: ObSpace.md),
            ObBanner(vm.error!),
          ],
          const SizedBox(height: ObSpace.md),
          Text(
            'Works with M-PESA and Equity statements, plus CSV and OFX exports.',
            textAlign: TextAlign.center,
            style: ObType.bodyMd(context),
          ),
        ],
      ),
    );
  }
}

class _Dropzone extends StatelessWidget {
  const _Dropzone({required this.reading, required this.onTap, this.fileName});
  final bool reading;
  final String? fileName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Semantics(
      button: true,
      label: 'Choose a statement file. PDF, CSV or OFX.',
      excludeSemantics: true,
      onTap: onTap,
      child: CustomPaint(
        foregroundPainter: _DashedRRectPainter(p.border, ObRadius.xl),
        child: Material(
          color: p.surface,
          borderRadius: BorderRadius.circular(ObRadius.xl),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: ObSpace.xl,
                horizontal: ObSpace.md,
              ),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(ObRadius.lg),
                    ),
                    child: reading
                        ? Padding(
                            padding: const EdgeInsets.all(13),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: p.brandText,
                            ),
                          )
                        : Icon(Icons.upload_file_outlined, color: p.brandText),
                  ),
                  const SizedBox(height: ObSpace.md),
                  Text(
                    reading
                        ? 'Reading ${fileName ?? 'your statement'}…'
                        : 'Choose a statement file',
                    textAlign: TextAlign.center,
                    style: ObType.headline(context),
                  ),
                  const SizedBox(height: ObSpace.xs),
                  Text('PDF, CSV or OFX', style: ObType.bodyMd(context)),
                  if (!reading) ...[
                    const SizedBox(height: ObSpace.md),
                    ObButton(
                      label: 'Choose file',
                      kind: ObButtonKind.secondary,
                      onPressed: onTap,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadCard extends StatelessWidget {
  const _ReadCard({
    required this.source,
    required this.peek,
    required this.onChange,
  });
  final StatementSource source;
  final StatementPeek peek;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final (checkText, checkColor) = switch (peek.check) {
      StatementCheck.balancesMatch => ('Balances match', p.good),
      StatementCheck.totalsMatch => ('Totals match', p.good),
      StatementCheck.unchecked => ('Check it in the preview', p.watch),
    };
    final count = peek.paymentCount;
    final range = (peek.from != null && peek.to != null)
        ? '${_date(peek.from!)} to ${_date(peek.to!)}'
        : null;
    return ObCard(
      padding: const EdgeInsets.all(ObSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            source.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ObType.bodyMd(context),
          ),
          const SizedBox(height: ObSpace.sm),
          Text(
            count == 1 ? '1 payment found' : '$count payments found',
            style: ObType.figure(context, size: 24),
          ),
          if (range != null) ...[
            const SizedBox(height: ObSpace.xs),
            Text(range, style: ObType.bodyMd(context)),
          ],
          const SizedBox(height: ObSpace.md),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: checkColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(ObRadius.md),
            ),
            child: Text(
              checkText,
              style: ObType.label(
                context,
              ).copyWith(color: checkColor, fontSize: 12),
            ),
          ),
          const SizedBox(height: ObSpace.md),
          Text(
            'You’ll sort these into categories next.',
            style: ObType.bodyMd(context),
          ),
          const SizedBox(height: ObSpace.xs),
          ObTextButton(label: 'Choose a different file', onPressed: onChange),
        ],
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 11) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}
