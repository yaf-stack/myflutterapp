import 'package:flutter/material.dart';
import 'package:learning/logics/logics.dart';
import 'package:learning/screens/components/your_todo_title.dart';

class Todo {
  final String title;
  bool isCompleted;

  Todo({required this.title, this.isCompleted = false});
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(title: 'Flutter Demo', home: const TodoScreen());
  }
}

class TodoScreen extends StatefulWidget {
  const TodoScreen({super.key});

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  List<Todo> todos = [];
  final TextEditingController controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    loadMyTask();
  }

  void loadMyTask() async {
    final loadedTodos = await readFromCache();
    setState(() {
      todos = loadedTodos;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppTitle(),
              Form(
                key: _formKey,
                child: ListTile(
                  title: TextFormField(
                    controller: controller,
                    decoration: const InputDecoration(
                      hintText: "Add a new task",
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return "Please enter a task";
                      }
                      if (value.length < 3) {
                        return "Task must be at least 3 characters long";
                      }
                      return null;
                    },
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      // Add task logic here
                      if ((_formKey.currentState?.validate() == false)) {
                        return;
                      }

                      setState(() {
                        todos.add(Todo(title: controller.text));
                        saveToCache(todos);
                        controller.clear();
                      });
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  physics: BouncingScrollPhysics(),
                  itemCount: todos.length,
                  itemBuilder: (context, index) {
                    final todo = todos[index];
                    return ToDoItem(
                      todo: todo,
                      isCompleted: todo.isCompleted,
                      onChanged: (newBool) {
                        setState(() {
                          todo.isCompleted = newBool ?? false;
                          saveToCache(todos);
                        });
                      },
                      onDelete: () {
                        setState(() {
                          todos.removeAt(index);
                          saveToCache(todos);
                        });
                      },
                    );
                  },
                ),
              ),
              RemainingText(todos: todos),
            ],
          ),
        ),
      ),
    );
  }
}

class ToDoItem extends StatelessWidget {
  const ToDoItem({
    super.key,
    required this.todo,
    required this.isCompleted,
    this.onChanged,
    this.onDelete,
  });

  final Todo todo;
  final bool isCompleted;
  final ValueChanged<bool?>? onChanged;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(),
          borderRadius: BorderRadius.circular(10),
        ),
        child: ListTile(
          leading: Checkbox(value: todo.isCompleted, onChanged: onChanged),

          title: Text(
            todo.title,
            style: TextStyle(
              decoration: todo.isCompleted
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
            ),
          ),

          trailing: IconButton(
            icon: const Icon(Icons.close),
            onPressed: onDelete,
            style: IconButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.black,
            ),
          ),
        ),
      ),
    );
  }
}
