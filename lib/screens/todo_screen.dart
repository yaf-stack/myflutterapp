import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:learning/logics/logics.dart';
import 'package:learning/models/todo.dart';
import 'package:learning/screens/alarm_ringing_screen.dart';
import 'package:learning/screens/components/your_todo_title.dart';
import 'package:learning/services/alarm_notification_service.dart';

class TodoScreen extends StatefulWidget {
  const TodoScreen({super.key});

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();

  List<Todo> todos = <Todo>[];
  TodoPriority _selectedPriority = TodoPriority.medium;
  DateTime _selectedDueDateTime = DateTime.now().add(const Duration(hours: 1));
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
    _titleController.dispose();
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

  String _formatTwoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  String _formatDateTime(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = _formatTwoDigits(value.minute);
    final amPm = value.hour >= 12 ? 'PM' : 'AM';
    return '${value.day}/${value.month}/${value.year} $hour:$minute $amPm';
  }

  String _formatDate(DateTime value) {
    return '${value.day}/${value.month}/${value.year}';
  }

  String _formatTime(TimeOfDay value) {
    final hour = value.hourOfPeriod == 0 ? 12 : value.hourOfPeriod;
    final minute = _formatTwoDigits(value.minute);
    return '$hour:$minute ${value.period == DayPeriod.am ? 'AM' : 'PM'}';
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

  List<Todo> get _sortedTodos {
    final sorted = [...todos];
    sorted.sort((a, b) {
      if (a.isCompleted != b.isCompleted) {
        return a.isCompleted ? 1 : -1;
      }
      return a.dueDateTime.compareTo(b.dueDateTime);
    });
    return sorted;
  }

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

  bool _isDue(Todo todo) {
    return !todo.isCompleted && !todo.dueDateTime.isAfter(DateTime.now());
  }

  Future<void> _pickDueDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDueDateTime,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null) {
      return;
    }

    setState(() {
      _selectedDueDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        _selectedDueDateTime.hour,
        _selectedDueDateTime.minute,
      );
    });
  }

  Future<void> _pickDueTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDueDateTime),
    );
    if (time == null) {
      return;
    }

    setState(() {
      _selectedDueDateTime = DateTime(
        _selectedDueDateTime.year,
        _selectedDueDateTime.month,
        _selectedDueDateTime.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _addTodo() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }

    if (_selectedDueDateTime.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a due date and time in the future.')),
      );
      return;
    }

    setState(() {
      todos = [
        ...todos,
        Todo(
          title: _titleController.text.trim(),
          dueDateTime: _selectedDueDateTime,
          priority: _selectedPriority,
        ),
      ];
      _titleController.clear();
      _selectedPriority = TodoPriority.medium;
      _selectedDueDateTime = DateTime.now().add(const Duration(hours: 1));
    });

    await _saveTasks();
    await AlarmNotificationService.instance.scheduleTodo(todos.last);
  }

  Future<void> _markCompleted(Todo todo) async {
    setState(() {
      todo.isCompleted = true;
      todo.alarmTriggered = false;
    });
    await _saveTasks();
    await AlarmNotificationService.instance.cancelTodo(todo);
  }

  Future<void> _snoozeTodo(Todo todo) async {
    setState(() {
      todo.dueDateTime = DateTime.now().add(const Duration(minutes: 10));
      todo.alarmTriggered = false;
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
    await _showAlarmScreen(todo);
  }

  Widget _buildAlarmHeader() {
    final nextAlarm = _nextAlarm;
    final now = DateTime.now();
    final isRinging = nextAlarm != null && !nextAlarm.isCompleted && !nextAlarm.dueDateTime.isAfter(now);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.fromLTRB(18, 6, 18, 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: isRinging
              ? [const Color(0xFFFF7043), const Color(0xFFC62828)]
              : [const Color(0xFF212121), const Color(0xFF424242)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            height: 54,
            width: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.alarm, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRinging ? 'Alarm ringing' : 'Next alarm',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  nextAlarm == null
                      ? 'No active alarms'
                      : nextAlarm.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  nextAlarm == null
                      ? 'Add a task with a due date and time'
                      : '${nextAlarm.priorityLabel} priority - Due ${_formatDateTime(nextAlarm.dueDateTime)}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _titleController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Task name',
                hintText: 'Enter a task',
                prefixIcon: Icon(Icons.task_alt),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a task';
                }
                if (value.trim().length < 3) {
                  return 'Task must be at least 3 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<TodoPriority>(
              key: ValueKey(_selectedPriority),
              initialValue: _selectedPriority,
              decoration: const InputDecoration(
                labelText: 'Priority',
                prefixIcon: Icon(Icons.flag),
                border: OutlineInputBorder(),
              ),
              items: TodoPriority.values
                  .map(
                    (priority) => DropdownMenuItem<TodoPriority>(
                      value: priority,
                      child: Text(_priorityLabel(priority)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) {
                  return;
                }
                setState(() {
                  _selectedPriority = value;
                });
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDueDate,
                    icon: const Icon(Icons.calendar_month),
                    label: Text(_formatDate(_selectedDueDateTime)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDueTime,
                    icon: const Icon(Icons.schedule),
                    label: Text(_formatTime(TimeOfDay.fromDateTime(_selectedDueDateTime))),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _addTodo,
                icon: const Icon(Icons.add_alarm),
                label: const Text('Add Alarm Task'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTodoCard(Todo todo) {
    final due = _isDue(todo);
    final completed = todo.isCompleted;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: completed
            ? const Color(0xFFE8F5E9)
            : due
                ? const Color(0xFFFFEBEE)
                : Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: completed
              ? const Color(0xFF66BB6A)
              : due
                  ? const Color(0xFFE53935)
                  : const Color(0xFFE0E0E0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: _priorityColor(todo.priority).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  todo.priorityLabel,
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
          const SizedBox(height: 14),
          Text(
            todo.title,
            style: TextStyle(
              fontSize: 24,
              height: 1.1,
              fontWeight: FontWeight.w900,
              decoration: completed ? TextDecoration.lineThrough : TextDecoration.none,
              color: completed ? Colors.grey.shade600 : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            completed
                ? 'Completed'
                : due
                    ? 'Alarm is ringing now'
                    : 'Will ring on ${_formatDateTime(todo.dueDateTime)}',
            style: TextStyle(
              fontSize: 14,
              color: completed
                  ? Colors.grey.shade600
                  : due
                      ? const Color(0xFFC62828)
                      : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: completed ? null : () => _markCompleted(todo),
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Complete'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: const Color(0xFF2E7D32),
                    disabledBackgroundColor: Colors.grey.shade400,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: completed ? null : () => _snoozeTodo(todo),
                  icon: const Icon(Icons.snooze),
                  label: const Text('Snooze 10m'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    foregroundColor: const Color(0xFFC62828),
                    side: const BorderSide(color: Color(0xFFC62828)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _deleteTodo(todo),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.notifications_active_outlined, size: 72, color: Colors.white70),
          const SizedBox(height: 12),
          const Text(
            'No alarm tasks yet',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add a task, choose a priority, and set the due date and time.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remainingCount = todos.where((todo) => !todo.isCompleted).length;
    final sortedTodos = _sortedTodos;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF8F3EE), Color(0xFFFDEBD3), Color(0xFFFFF8F1)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.only(bottom: bottomInset),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(),
              slivers: [
                const SliverToBoxAdapter(child: AppTitle()),
                SliverToBoxAdapter(child: _buildAlarmHeader()),
                SliverToBoxAdapter(child: _buildForm()),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                    child: Row(
                      children: [
                        Text(
                          'Your alarms',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.grey.shade900,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$remainingCount remaining',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (todos.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        return _buildTodoCard(sortedTodos[index]);
                      },
                      childCount: sortedTodos.length,
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 12),
                    child: Text(
                      todos.isEmpty
                          ? 'Start by creating your first alarm task'
                          : 'Tap complete when the task is done',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
