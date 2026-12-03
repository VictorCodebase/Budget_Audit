import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../onboarding_tokens.dart';

/// Placeholder mascot. Emotion is passed as a comment at each call site, never
/// shown as text. Declare assets/images/300x300.png in pubspec.yaml.
class ObMascot extends StatelessWidget {
  const ObMascot({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(ObRadius.lg),
    child: Image.asset(
      'assets/images/300x300.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    ),
  );
}

/// Mascot, title and one supporting line. [compact] puts the mascot beside the
/// text for dense steps.
class ObStepHeader extends StatelessWidget {
  const ObStepHeader({
    super.key,
    required this.title,
    this.body,
    this.compact = false,
    this.mascotSize,
  });
  final String title;
  final String? body;
  final bool compact;
  final double? mascotSize;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: compact
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: ObType.display(context),
            textAlign: compact ? TextAlign.start : TextAlign.center,
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: ObSpace.sm),
          Text(
            body!,
            style: ObType.bodyLg(context),
            textAlign: compact ? TextAlign.start : TextAlign.center,
          ),
        ],
      ],
    );
    if (compact) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: text),
          const SizedBox(width: ObSpace.md),
          ObMascot(size: mascotSize ?? 56),
        ],
      );
    }
    return Column(
      children: [
        ObMascot(size: mascotSize ?? 72),
        const SizedBox(height: ObSpace.lg),
        text,
      ],
    );
  }
}

enum ObButtonKind { primary, secondary }

class ObButton extends StatelessWidget {
  const ObButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = ObButtonKind.primary,
    this.busy = false,
    this.expand = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final ObButtonKind kind;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final primary = kind == ObButtonKind.primary;
    Color bg(Set<WidgetState> s) {
      if (s.contains(WidgetState.disabled)) {
        return primary ? p.brand.withValues(alpha: 0.35) : p.surfaceAlt;
      }
      if (s.contains(WidgetState.hovered) || s.contains(WidgetState.pressed)) {
        return primary ? p.brandHover : p.border;
      }
      return primary ? p.brand : p.surfaceAlt;
    }

    final fg = primary ? p.onBrand : p.ink;
    return FilledButton(
      onPressed: busy ? () {} : onPressed,
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(
          Size(expand ? double.infinity : 0, 44),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        ),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ObRadius.md),
            side: primary ? BorderSide.none : BorderSide(color: p.border),
          ),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(bg),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) && !primary ? p.inkMuted : fg,
        ),
        textStyle: WidgetStatePropertyAll(ObType.label(context)),
      ),
      child: busy
          ? SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          : Text(label),
    );
  }
}

class ObTextButton extends StatelessWidget {
  const ObTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final style = TextButton.styleFrom(
      foregroundColor: p.ink,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: ObType.label(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ObRadius.md),
      ),
    );
    return icon == null
        ? TextButton(onPressed: onPressed, style: style, child: Text(label))
        : TextButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
  }
}

/// Labelled input. Recessed fill, turns white with a brand border on focus.
class ObField extends StatefulWidget {
  const ObField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
    this.suffix,
    this.autofillHints,
    this.textAlign = TextAlign.start,
    this.textInputAction,
    this.autofocus = false,
    this.errorText,
    this.largeText = false,
  });
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? suffix;
  final Iterable<String>? autofillHints;
  final TextAlign textAlign;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final String? errorText;
  final bool largeText;

  @override
  State<ObField> createState() => _ObFieldState();
}

class _ObFieldState extends State<ObField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(ObRadius.md),
      borderSide: BorderSide(color: c, width: w),
    );
    final hasError = widget.errorText != null;
    final base = ObType.bodyLg(context).copyWith(color: p.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: ObType.label(context)),
        const SizedBox(height: ObSpace.sm),
        TextField(
          controller: widget.controller,
          focusNode: _focus,
          obscureText: widget.obscure,
          enableSuggestions: !widget.obscure,
          autocorrect: false,
          keyboardType: widget.keyboardType,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          inputFormatters: widget.inputFormatters,
          autofillHints: widget.autofillHints,
          textAlign: widget.textAlign,
          textInputAction: widget.textInputAction,
          autofocus: widget.autofocus,
          cursorColor: p.brand,
          style: widget.largeText
              ? base.copyWith(
                  fontSize: 24,
                  letterSpacing: 8,
                  fontWeight: FontWeight.w600,
                )
              : base,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: _focus.hasFocus ? p.surface : p.surfaceAlt,
            hintText: widget.hint,
            hintStyle: base.copyWith(
              color: p.inkMuted,
              letterSpacing: 0,
              fontSize: widget.largeText ? 16 : null,
            ),
            suffixIcon: widget.suffix,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            border: border(p.border, 1),
            enabledBorder: border(hasError ? p.error : p.border, 1),
            focusedBorder: border(hasError ? p.error : p.brand, 1.5),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: ObSpace.xs),
          Text(
            widget.errorText!,
            style: ObType.bodyMd(context).copyWith(color: p.error),
          ),
        ],
      ],
    );
  }
}

enum ObBannerKind { error, info }

class ObBanner extends StatelessWidget {
  const ObBanner(
    this.text, {
    super.key,
    this.kind = ObBannerKind.error,
    this.icon,
  });
  final String text;
  final ObBannerKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final isError = kind == ObBannerKind.error;
    final color = isError ? p.error : p.brandText;
    return Semantics(
      liveRegion: isError,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(ObRadius.lg),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon ?? (isError ? Icons.error_outline : Icons.info_outline),
              size: 20,
              color: color,
            ),
            const SizedBox(width: ObSpace.sm),
            Expanded(
              child: Text(
                text,
                style: ObType.bodyMd(context).copyWith(color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// White raised sheet with the hairline border.
class ObCard extends StatelessWidget {
  const ObCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(ObSpace.md),
    this.tinted = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: tinted ? p.surfaceAlt : p.surface,
        borderRadius: BorderRadius.circular(ObRadius.lg),
        border: Border.all(color: p.border),
      ),
      child: child,
    );
  }
}

class ObPrivacyNote extends StatelessWidget {
  const ObPrivacyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.lock_outline, size: 14, color: p.inkMuted),
        const SizedBox(width: ObSpace.xs),
        Flexible(
          child: Text(
            text,
            style: ObType.bodyMd(context).copyWith(fontSize: 12),
          ),
        ),
      ],
    );
  }
}
