import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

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
    return MaterialApp(title: 'Flutter Demo', home: const MyHomePage());
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  List<Todo> todos = [];
  final TextEditingController controller = TextEditingController();
  final finishedTask = [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 30),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Your To Do",
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            ListTile(
              title: TextField(
                controller: controller,
                decoration: const InputDecoration(hintText: "Add a new task"),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.add),
                onPressed: () {
                  // Add task logic here

                  setState(() {
                    todos.add(Todo(title: controller.text));
                    controller.clear();
                  });
                },
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                itemCount: todos.length,
                itemBuilder: (context, index) {
                  return Center(
                    child: Container(
                      margin: EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: ListTile(
                        leading: Checkbox(
                          value: todos[index].isCompleted,
                          onChanged: (newbool) {
                            // Update task completion status logic here
                            setState(() {
                              todos[index].isCompleted = newbool ?? false;
                              if (newbool == true) {}
                            });
                          },
                        ),
              
                        title: Text(
                          todos[index].title,
                          style: TextStyle(
                            decoration: todos[index].isCompleted
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                          ),
                        ),
              
                        trailing: IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            // Delete task logic here
                            setState(() {
                              todos.remove(todos[index]);
                            });
                          },
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            foregroundColor: Colors.black,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Text(
              "Your remianing todos ${todos.where((n) => !n.isCompleted).length}",
            ),
          ],
        ),
      ),
    );
  }
}
