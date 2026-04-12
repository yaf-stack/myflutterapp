import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:learning/logics/logics.dart';
import 'package:learning/models/todo.dart';
import 'package:learning/screens/add_todo_sheet.dart';
import 'package:learning/screens/alarm_ringing_screen.dart';
import 'package:learning/screens/components/your_todo_title.dart';
import 'package:learning/services/alarm_notification_service.dart';

enum TaskFilter { all, incomplete, completed }

class TodoScreen extends StatefulWidget {
  const TodoScreen({super.key});

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  List<Todo> todos = <Todo>[];
  TaskFilter _filter = TaskFilter.all;
  Timer? _ticker;
  StreamSubscription<NotificationResponse>? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    _loadTasks();
    _notificationSubscription =
        AlarmNotificationService.instance.responses.listen(
      _handleNotificationResponse,
    );
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _notificationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadTasks() async {
    final loadedTodos = await readFromCache();
    if (!mounted) {
      return;
    }
    setState(() {
      todos = loadedTodos;
    });
    await AlarmNotificationService.instance.rescheduleAll(todos);

    final launchResponse = AlarmNotificationService.instance.consumeLaunchResponse();
    if (launchResponse != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleNotificationResponse(launchResponse);
      });
    }
  }

  Future<void> _saveTasks() async {
    await saveToCache(todos);
  }

  String _formatTwoDigits(int value) => value.toString().padLeft(2, '0');

  String _formatDateTime(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = _formatTwoDigits(value.minute);
    final amPm = value.hour >= 12 ? 'PM' : 'AM';
    return '${value.day}/${value.month}/${value.year} $hour:$minute $amPm';
  }

  String _priorityLabel(TodoPriority priority) {
    switch (priority) {
      case TodoPriority.low:
        return 'Low';
      case TodoPriority.medium:
        return 'Medium';
      case TodoPriority.high:
        return 'High';
    }
  }

  Color _priorityColor(TodoPriority priority) {
    switch (priority) {
      case TodoPriority.low:
        return const Color(0xFF2E7D32);
      case TodoPriority.medium:
        return const Color(0xFFF9A825);
      case TodoPriority.high:
        return const Color(0xFFC62828);
    }
  }

  bool _isDue(Todo todo) {
    return !todo.isCompleted && !todo.dueDateTime.isAfter(DateTime.now());
  }

  List<Todo> get _visibleTodos {
    final filtered = switch (_filter) {
      TaskFilter.all => todos,
      TaskFilter.incomplete => todos.where((todo) => !todo.isCompleted).toList(),
      TaskFilter.completed => todos.where((todo) => todo.isCompleted).toList(),
    };

    final sorted = [...filtered];
    sorted.sort((a, b) {
      if (a.isCompleted != b.isCompleted) {
        return a.isCompleted ? 1 : -1;
      }
      return a.dueDateTime.compareTo(b.dueDateTime);
    });
    return sorted;
  }

  int get _pendingCount => todos.where((todo) => !todo.isCompleted).length;
  int get _completedCount => todos.where((todo) => todo.isCompleted).length;

  Todo? get _nextAlarm {
    final pending = todos.where((todo) => !todo.isCompleted).toList()
      ..sort((a, b) => a.dueDateTime.compareTo(b.dueDateTime));
    if (pending.isEmpty) {
      return null;
    }

    final now = DateTime.now();
    final dueNow = pending.where((todo) => !todo.dueDateTime.isAfter(now));
    return dueNow.isNotEmpty ? dueNow.first : pending.first;
  }

  Future<void> _openAddTodoSheet() async {
    final newTodo = await showModalBottomSheet<Todo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AddTodoSheet(),
    );

    if (newTodo == null) {
      return;
    }

    setState(() {
      todos = [...todos, newTodo];
    });

    await _saveTasks();
    await AlarmNotificationService.instance.scheduleTodo(newTodo);
  }

  Future<void> _markCompleted(Todo todo) async {
    setState(() {
      todo.isCompleted = true;
      todo.alarmTriggered = false;
    });
    await _saveTasks();
    await AlarmNotificationService.instance.cancelTodo(todo);
  }

  Future<void> _markIncomplete(Todo todo) async {
    setState(() {
      todo.isCompleted = false;
      todo.alarmTriggered = false;
      if (todo.dueDateTime.isBefore(DateTime.now().add(const Duration(seconds: 1)))) {
        todo.dueDateTime = DateTime.now().add(const Duration(minutes: 5));
      }
    });
    await _saveTasks();
    await AlarmNotificationService.instance.scheduleTodo(todo);
  }

  Future<void> _snoozeTodo(Todo todo) async {
    setState(() {
      todo.dueDateTime = DateTime.now().add(const Duration(minutes: 10));
      todo.alarmTriggered = false;
      todo.isCompleted = false;
    });
    await _saveTasks();
    await AlarmNotificationService.instance.scheduleTodo(todo);
  }

  Future<void> _deleteTodo(Todo todo) async {
    setState(() {
      todos.removeWhere((item) => item.id == todo.id);
    });
    await _saveTasks();
    await AlarmNotificationService.instance.cancelTodo(todo);
  }

  Todo? _findTodoById(String id) {
    for (final todo in todos) {
      if (todo.id == id) {
        return todo;
      }
    }
    return null;
  }

  Todo? _todoFromResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(payload) as Map<String, dynamic>;
      final responseTodo = Todo.fromJson(decoded);
      return _findTodoById(responseTodo.id) ?? responseTodo;
    } catch (_) {
      return null;
    }
  }

  Future<void> _showAlarmScreen(Todo todo) async {
    if (!mounted) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AlarmRingingScreen(
          todo: todo,
          onComplete: _markCompleted,
          onSnooze: _snoozeTodo,
        ),
        fullscreenDialog: true,
      ),
    );
  }

  Future<void> _handleNotificationResponse(NotificationResponse response) async {
    final todo = _todoFromResponse(response);
    if (todo == null) {
      return;
    }

    switch (response.actionId) {
      case AlarmNotificationService.actionComplete:
        await _markCompleted(todo);
        return;
      case AlarmNotificationService.actionSnooze:
        await _snoozeTodo(todo);
        return;
      default:
        await _showAlarmScreen(todo);
        return;
    }
  }

  Widget _buildOverviewCard(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white70),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final nextAlarm = _nextAlarm;
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF111111), Color(0xFF3A1010)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildOverviewCard('Pending', '$_pendingCount', Icons.alarm, const Color(0xFFC62828)),
              const SizedBox(width: 12),
              _buildOverviewCard('Completed', '$_completedCount', Icons.check_circle, const Color(0xFF2E7D32)),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            nextAlarm == null ? 'No active alarm' : 'Next alarm',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            nextAlarm == null ? 'Tap + to create a task' : nextAlarm.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            nextAlarm == null
                ? 'Simple, fast, and built like an alarm.'
                : '${_priorityLabel(nextAlarm.priority)} priority - ${_formatDateTime(nextAlarm.dueDateTime)}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPills() {
    final filters = <TaskFilter, String>{
      TaskFilter.all: 'All',
      TaskFilter.incomplete: 'Incomplete',
      TaskFilter.completed: 'Completed',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
      child: Row(
        children: filters.entries.map((entry) {
          final selected = _filter == entry.key;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(entry.value),
                selected: selected,
                onSelected: (_) {
                  setState(() {
                    _filter = entry.key;
                  });
                },
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : Colors.black87,
                ),
                selectedColor: const Color(0xFF111111),
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTodoCard(Todo todo) {
    final completed = todo.isCompleted;
    final due = _isDue(todo);

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: completed
            ? const Color(0xFFE9F7EC)
            : due
                ? const Color(0xFFFFECEC)
                : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: completed
              ? const Color(0xFF66BB6A)
              : due
                  ? const Color(0xFFE53935)
                  : const Color(0xFFE7E7E7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _priorityColor(todo.priority).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _priorityLabel(todo.priority),
                  style: TextStyle(
                    color: _priorityColor(todo.priority),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                due ? 'Due now' : _formatDateTime(todo.dueDateTime),
                style: TextStyle(
                  color: due ? const Color(0xFFC62828) : Colors.grey.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            todo.title,
            style: TextStyle(
              fontSize: 22,
              height: 1.05,
              fontWeight: FontWeight.w900,
              color: completed ? Colors.grey.shade600 : Colors.black87,
              decoration: completed ? TextDecoration.lineThrough : TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            completed
                ? 'Completed'
                : due
                    ? 'Alarm is ringing'
                    : 'Scheduled for ${_formatDateTime(todo.dueDateTime)}',
            style: TextStyle(
              color: completed
                  ? Colors.grey.shade600
                  : due
                      ? const Color(0xFFC62828)
                      : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!completed)
                FilledButton.icon(
                  onPressed: () => _markCompleted(todo),
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Complete'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                  ),
                ),
              if (!completed)
                OutlinedButton.icon(
                  onPressed: () => _snoozeTodo(todo),
                  icon: const Icon(Icons.snooze),
                  label: const Text('Snooze 10m'),
                ),
              if (completed)
                OutlinedButton.icon(
                  onPressed: () => _markIncomplete(todo),
                  icon: const Icon(Icons.undo),
                  label: const Text('Reopen'),
                ),
              TextButton.icon(
                onPressed: () => _deleteTodo(todo),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final message = switch (_filter) {
      TaskFilter.all => 'No tasks yet. Tap + to add your first alarm task.',
      TaskFilter.incomplete => 'No incomplete tasks right now.',
      TaskFilter.completed => 'No completed tasks yet.',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _filter == TaskFilter.completed
                  ? Icons.check_circle_outline
                  : Icons.notifications_active_outlined,
              size: 72,
              color: Colors.black26,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBodySlivers() {
    return [
      const SliverToBoxAdapter(child: AppTitle()),
      SliverToBoxAdapter(child: _buildHeader()),
      SliverToBoxAdapter(child: _buildFilterPills()),
      if (_visibleTodos.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildEmptyState(),
        )
      else
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildTodoCard(_visibleTodos[index]),
            childCount: _visibleTodos.length,
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 96)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F2EB),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddTodoSheet,
        icon: const Icon(Icons.add),
        label: const Text('Add task'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _filter.index,
        onTap: (index) {
          setState(() {
            _filter = TaskFilter.values[index];
          });
        },
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.list_alt), label: 'All'),
          BottomNavigationBarItem(icon: Icon(Icons.alarm_on), label: 'Pending'),
          BottomNavigationBarItem(icon: Icon(Icons.check_circle), label: 'Done'),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF7F2EB), Color(0xFFFDF8F2)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _loadTasks,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: _buildBodySlivers(),
            ),
          ),
        ),
      ),
    );
  }
}
