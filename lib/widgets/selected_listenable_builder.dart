import 'package:flutter/widgets.dart';

/// Listens to a controller but rebuilds only when the selected UI data changes.
/// Keep the selectors inexpensive: position notifications can arrive frequently.
class SelectedListenableBuilder<T> extends StatefulWidget {
  const SelectedListenableBuilder({
    super.key,
    required this.listenable,
    required this.select,
    required this.builder,
    this.equals,
    this.child,
  });

  final Listenable listenable;
  final T Function() select;
  final bool Function(T previous, T next)? equals;
  final Widget Function(BuildContext context, T value, Widget? child) builder;
  final Widget? child;

  @override
  State<SelectedListenableBuilder<T>> createState() =>
      _SelectedListenableBuilderState<T>();
}

class _SelectedListenableBuilderState<T>
    extends State<SelectedListenableBuilder<T>> {
  late T _value;

  @override
  void initState() {
    super.initState();
    _value = widget.select();
    widget.listenable.addListener(_onChange);
  }

  void _onChange() {
    if (!mounted) return;
    final next = widget.select();
    if (widget.equals?.call(_value, next) ?? (_value == next)) return;
    setState(() => _value = next);
  }

  @override
  void didUpdateWidget(covariant SelectedListenableBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable.removeListener(_onChange);
      widget.listenable.addListener(_onChange);
    }
    // A parent can change a selector's inputs without notifying the controller.
    _value = widget.select();
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_onChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _value, widget.child);
}
