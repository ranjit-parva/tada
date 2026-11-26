import 'package:flutter/widgets.dart';

/// Wraps a task's card so it can wobble when the task is ticked (look B's "jelly").
///
/// T5 `fun` is adding `JellyCard({required bool done, required Color tint, required Widget
/// child})` in `lib/fun/`; until it lands on main this passes the card through, and then it
/// becomes `JellyCard(done: done, tint: tint, child: child)`.
Widget jellyCard({
  required bool done,
  required Color tint,
  required Widget child,
}) => child;
