import 'package:flutter/widgets.dart';

/// Keeps a single subscription while this keyed view remains mounted.
/// Change the key when account, conversation or explicit refresh changes.
class ViewRequest<T> extends StatefulWidget {
  const ViewRequest({
    required Key key,
    required this.open,
    required this.builder,
  }) : super(key: key);

  final Stream<T> Function() open;
  final AsyncWidgetBuilder<T> builder;

  @override
  State<ViewRequest<T>> createState() => _ViewRequestState<T>();
}

class _ViewRequestState<T> extends State<ViewRequest<T>> {
  late final Stream<T> _stream = widget.open();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<T>(stream: _stream, builder: widget.builder);
}
