import 'package:flutter/material.dart';

import '../../app/v2_store.dart';
import '../../design/components/v2_components.dart';

typedef V2SnapshotBuilder =
    Widget Function(
      BuildContext context,
      V2Snapshot snapshot,
      VoidCallback reload,
    );

class V2SnapshotView extends StatefulWidget {
  const V2SnapshotView({
    required this.store,
    required this.builder,
    this.at,
    super.key,
  });

  final V2Store store;
  final DateTime? at;
  final V2SnapshotBuilder builder;

  @override
  State<V2SnapshotView> createState() => _V2SnapshotViewState();
}

class _V2SnapshotViewState extends State<V2SnapshotView> {
  late Future<V2Snapshot> _snapshot;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.store.loadSnapshot(at: widget.at);
  }

  @override
  void didUpdateWidget(covariant V2SnapshotView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store || oldWidget.at != widget.at) {
      _snapshot = widget.store.loadSnapshot(at: widget.at);
    }
  }

  void _reload() {
    setState(() {
      _snapshot = widget.store.loadSnapshot(at: widget.at);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<V2Snapshot>(
      future: _snapshot,
      builder: (context, result) {
        if (result.hasError) {
          return V2ErrorState(
            message: 'Your budget data could not be loaded.',
            onRetry: _reload,
          );
        }
        if (!result.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return widget.builder(context, result.requireData, _reload);
      },
    );
  }
}

Widget v2SectionTitle(BuildContext context, String title) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
}

String colorToHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

int? parseMoneyInput(String value) {
  final normalized = value.replaceAll(',', '').trim();
  final amount = num.tryParse(normalized);
  if (amount == null || amount.isNaN || amount.isInfinite || amount < 0) {
    return null;
  }
  return (amount * 100).round();
}
