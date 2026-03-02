import 'package:flutter/material.dart';
import 'package:learning/screens/todo_screen.dart';

class AppTitle extends StatelessWidget {
  const AppTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          "Your To Do",
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class RemainingText extends StatelessWidget {
  const RemainingText({super.key, required this.todos});

  final List<Todo> todos;

  @override
  Widget build(BuildContext context) {
    return Text(
      "Your remianing todos ${todos.where((n) => !n.isCompleted).length}",
    );
  }
}
