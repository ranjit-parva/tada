import 'models.dart';

/// A list Tada starts with on first run.
class StarterList {
  const StarterList(this.name, this.emoji, this.color, this.tasks);

  final String name;
  final String emoji;
  final ListColor color;
  final List<StarterTask> tasks;
}

/// A task in a [StarterList].
class StarterTask {
  const StarterTask(this.title, {this.dueToday = false});

  final String title;

  /// Due today, so the Today view and a due chip show something on first run.
  final bool dueToday;
}

/// What a new user sees: a list whose tasks teach the app, and a second list so lists
/// are visible from the start. Added once, on first run (see `TadaRepository.open`).
const List<StarterList> starterLists = [
  StarterList('My Tasks', '✨', ListColor.violet, [
    StarterTask('Tap the circle to finish me 🎉', dueToday: true),
    StarterTask('Swipe me away to delete'),
    StarterTask("Add one: try 'water plants tomorrow 9am'"),
  ]),
  StarterList('Groceries', '🛒', ListColor.green, [
    StarterTask('Avocados 🥑'),
    StarterTask('Coffee ☕'),
  ]),
];

/// The list made when there would otherwise be none.
const String defaultListName = 'My Tasks';
