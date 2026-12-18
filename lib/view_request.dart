import 'package:flutter/widgets.dart';

/// Keeps a single subscription while this keyed view remains mounted.
/// Change the key when account or conversation changes; change [revision] to
/// reopen the same query while keeping the last data on screen.
class ViewRequest<T> extends StatefulWidget {
  const ViewRequest({
    required Key key,
    required this.open,
    required this.builder,
    this.revision,
  }) : super(key: key);

  final Stream<T> Function() open;
  final AsyncWidgetBuilder<T> builder;

  /// Not part of the key: when it changes the stream is reopened but the last
  /// data stays visible (snapshot keeps data while waiting).
  final Object? revision;

  @override
  State<ViewRequest<T>> createState() => _ViewRequestState<T>();
}

class _ViewRequestState<T> extends State<ViewRequest<T>> {
  late Stream<T> _stream = widget.open();

  @override
  void didUpdateWidget(ViewRequest<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // StreamBuilder cancels the old subscription and keeps the previous data.
    if (oldWidget.revision != widget.revision) _stream = widget.open();
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<T>(stream: _stream, builder: widget.builder);
}
