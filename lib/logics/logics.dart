import 'dart:convert';

import 'package:learning/models/todo.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> saveToCache(List<Todo> todos) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final List<String> todo =
      todos.map((todo) => jsonEncode(todo.toJson())).toList();

  await prefs.setStringList('tasks', todo);
}

Future<List<Todo>> readFromCache() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final List<String>? savedTask = prefs.getStringList('tasks');
  if (savedTask != null) {
    return savedTask.map((task) {
      try {
        return Todo.fromJson(jsonDecode(task) as Map<String, dynamic>);
      } catch (_) {
        return Todo(
          title: task,
          dueDateTime: DateTime.now().add(const Duration(hours: 1)),
        );
      }
    }).toList();
  }
  return [];
}
