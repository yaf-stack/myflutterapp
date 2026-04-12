import 'package:learning/screens/todo_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> saveToCache(List<Todo> todos) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  List<String> todo = todos.map((todo) => todo.title).toList();

  await prefs.setStringList('tasks', todo);
}

Future<List<Todo>> readFromCache() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final List<String>? savedTask = prefs.getStringList('tasks');
  if (savedTask != null) {
    return savedTask.map((title) => Todo(title: title)).toList();
  }
  return [];
}
