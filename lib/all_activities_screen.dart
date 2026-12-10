import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:planify_mobile/activity_creation_screen.dart';
import 'package:planify_mobile/services/activities_api.dart';
import 'package:planify_mobile/services/auth_api.dart';

class AllActivitiesScreen extends StatefulWidget {
  const AllActivitiesScreen({
    super.key,
    required this.session,
    required this.activitiesApi,
    this.initialActivities = const [],
  });

  final AuthSession session;
  final ActivitiesApi activitiesApi;
  final List<PlanifyActivity> initialActivities;

  @override
  State<AllActivitiesScreen> createState() => _AllActivitiesScreenState();
}

enum _DateFilter { all, today, upcoming }

class _AllActivitiesScreenState extends State<AllActivitiesScreen> {
  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  List<PlanifyActivity> _activities = [];
  final Set<int> _busyActivityIds = {};
  _DateFilter _dateFilter = _DateFilter.all;
  String? _categoryFilter;
  String? _priorityFilter;
  bool _isLoading = true;
  String? _error;
  bool _hasLoadedInitialActivities = false;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  Future<void> _loadActivities() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final activities = await widget.activitiesApi.fetchActivities(
        accessToken: widget.session.accessToken,
      );
      final activitiesById = <int, PlanifyActivity>{
        if (!_hasLoadedInitialActivities)
          for (final activity in widget.initialActivities)
            activity.id: activity,
        for (final activity in activities) activity.id: activity,
      };
      final mergedActivities = activitiesById.values.toList()
        ..sort((first, second) => first.startsAt.compareTo(second.startsAt));
      if (mounted) {
        setState(() {
          _activities = mergedActivities;
          _hasLoadedInitialActivities = true;
        });
      }
    } on ActivitiesApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  List<PlanifyActivity> get _visibleActivities {
    final now = DateTime.now();
    return _activities.where((activity) {
      final matchesDate = switch (_dateFilter) {
        _DateFilter.all => true,
        _DateFilter.today => _isToday(activity.startsAt),
        _DateFilter.upcoming => activity.startsAt.isAfter(now),
      };
      final matchesCategory =
          _categoryFilter == null || activity.category == _categoryFilter;
      final matchesPriority =
          _priorityFilter == null || activity.priority == _priorityFilter;
      return matchesDate && matchesCategory && matchesPriority;
    }).toList();
  }

  int get _pendingCount =>
      _activities.where((activity) => !activity.isCompleted).length;

  int get _pendingTodayCount => _activities
      .where((activity) => !activity.isCompleted && _isToday(activity.startsAt))
      .length;

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  Future<void> _openFilters() async {
    final categories =
        _activities
            .map((activity) => activity.category)
            .whereType<String>()
            .where((category) => category.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    var selectedCategory = _categoryFilter;
    var selectedPriority = _priorityFilter;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filtrar actividades',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Categoría',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilterChip(
                      label: const Text('Todas'),
                      selected: selectedCategory == null,
                      onSelected: (_) =>
                          setSheetState(() => selectedCategory = null),
                    ),
                    for (final category in categories)
                      FilterChip(
                        label: Text(category),
                        selected: selectedCategory == category,
                        onSelected: (_) => setSheetState(
                          () => selectedCategory = selectedCategory == category
                              ? null
                              : category,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Prioridad',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('Todas'),
                      selected: selectedPriority == null,
                      onSelected: (_) =>
                          setSheetState(() => selectedPriority = null),
                    ),
                    for (final priority in ['Alta', 'Media', 'Baja'])
                      FilterChip(
                        label: Text(priority),
                        selected: selectedPriority == priority,
                        onSelected: (_) => setSheetState(
                          () => selectedPriority = selectedPriority == priority
                              ? null
                              : priority,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _categoryFilter = null;
                          _priorityFilter = null;
                        });
                        Navigator.of(sheetContext).pop();
                      },
                      child: const Text('Limpiar'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _categoryFilter = selectedCategory;
                          _priorityFilter = selectedPriority;
                        });
                        Navigator.of(sheetContext).pop();
                      },
                      child: const Text('Aplicar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleCompleted(PlanifyActivity activity) async {
    setState(() => _busyActivityIds.add(activity.id));
    try {
      final updated = await widget.activitiesApi.setActivityCompleted(
        id: activity.id,
        accessToken: widget.session.accessToken,
        completed: !activity.isCompleted,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _replaceActivity(updated);
      });
      _showMessage(
        updated.isCompleted
            ? 'Actividad completada.'
            : 'Actividad marcada como pendiente.',
      );
    } on ActivitiesApiException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busyActivityIds.remove(activity.id));
      }
    }
  }

  Future<void> _toggleReminder(PlanifyActivity activity) async {
    setState(() => _busyActivityIds.add(activity.id));
    final enabled = activity.reminderEnabled != true;
    try {
      final updated = await widget.activitiesApi.setActivityReminderEnabled(
        id: activity.id,
        accessToken: widget.session.accessToken,
        enabled: enabled,
        minutesBefore: activity.reminderMinutesBefore ?? 15,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _replaceActivity(updated);
      });
      _showMessage(
        enabled ? 'Recordatorio activado.' : 'Recordatorio desactivado.',
      );
    } on ActivitiesApiException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busyActivityIds.remove(activity.id));
      }
    }
  }

  void _replaceActivity(PlanifyActivity updated) {
    final index = _activities.indexWhere((item) => item.id == updated.id);
    if (index >= 0) {
      _activities[index] = updated;
      _activities.sort(
        (first, second) => first.startsAt.compareTo(second.startsAt),
      );
    }
  }

  Future<void> _editActivity(PlanifyActivity activity) async {
    final updated = await Navigator.of(context).push<PlanifyActivity>(
      MaterialPageRoute<PlanifyActivity>(
        builder: (_) => ActivityCreationScreen(
          session: widget.session,
          activitiesApi: widget.activitiesApi,
          activity: activity,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _replaceActivity(updated);
      });
    }
  }

  Future<void> _deleteActivity(PlanifyActivity activity) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar actividad'),
        content: Text('¿Deseas eliminar "${activity.title}"?'),
        actions: [
          TextButton(
            key: const Key('cancel-delete-all-activity'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm-delete-all-activity'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB3261E),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _busyActivityIds.add(activity.id));
    try {
      await widget.activitiesApi.deleteActivity(
        id: activity.id,
        accessToken: widget.session.accessToken,
      );
      if (mounted) {
        setState(() {
          _activities.removeWhere((item) => item.id == activity.id);
        });
        _showMessage('Actividad eliminada.');
      }
    } on ActivitiesApiException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busyActivityIds.remove(activity.id));
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final filterCount =
        (_categoryFilter == null ? 0 : 1) + (_priorityFilter == null ? 0 : 1);

    return Scaffold(
      backgroundColor: const Color(0xFFF9FCFA),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadActivities,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  children: [
                    _buildHeader(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mis actividades',
                            key: Key('all-activities-title'),
                            style: TextStyle(
                              fontSize: 21,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Text(
                            'Actividades pendientes',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 18),
                          _buildTodaySummary(),
                          const SizedBox(height: 16),
                          _buildDateAndCount(today),
                          const SizedBox(height: 14),
                          _buildFilters(filterCount),
                        ],
                      ),
                    ),
                    _buildActivityList(),
                  ],
                ),
              ),
            ),
            NavigationBar(
              height: 66,
              selectedIndex: 1,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (index) {
                if (index == 0) {
                  Navigator.of(context).pop();
                }
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Inicio',
                ),
                NavigationDestination(
                  icon: Icon(Icons.assignment_outlined),
                  selectedIcon: Icon(Icons.assignment_rounded),
                  label: 'Actividades',
                ),
                NavigationDestination(
                  icon: Icon(Icons.notifications_none_rounded),
                  label: 'Recordatorios',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  label: 'Perfil',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 133,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/all_activities_header.png',
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            semanticLabel: 'Planify, asistente IA',
          ),
          Positioned(
            left: 4,
            top: 4,
            child: IconButton(
              key: const Key('back-from-all-activities'),
              tooltip: 'Volver',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: Color(0xFF00994B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTodaySummary() {
    return Container(
      key: const Key('all-activities-today-summary'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFD9F9E6),
        borderRadius: BorderRadius.circular(13),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(
            Icons.event_available_rounded,
            color: Color(0xFF006B37),
            size: 25,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '¡Tienes $_pendingTodayCount actividades para hoy!',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateAndCount(DateTime today) {
    return Row(
      children: [
        const Icon(
          Icons.calendar_month_outlined,
          size: 20,
          color: Color(0xFF111827),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Hoy, ${today.day} de ${_months[today.month - 1]}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFE5E5E5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            '$_pendingCount actividades pendientes',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildFilters(int filterCount) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _dateFilterChip('Todas', _DateFilter.all),
          const SizedBox(width: 6),
          _dateFilterChip('Hoy', _DateFilter.today),
          const SizedBox(width: 6),
          _dateFilterChip('Próximas', _DateFilter.upcoming),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            key: const Key('all-activities-filter-button'),
            onPressed: _openFilters,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF111827),
              side: const BorderSide(color: Color(0xFFD5DADF)),
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
            icon: const Icon(Icons.filter_list_rounded, size: 18),
            label: Text(
              filterCount == 0 ? 'Filtrar' : 'Filtrar ($filterCount)',
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateFilterChip(String label, _DateFilter filter) {
    final selected = _dateFilter == filter;
    return ChoiceChip(
      key: Key('activities-filter-${filter.name}'),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _dateFilter = filter),
      labelStyle: TextStyle(
        color: selected ? Colors.white : const Color(0xFF111827),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFF075B9A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 1),
    );
  }

  Widget _buildActivityList() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(
          child: CircularProgressIndicator(key: Key('all-activities-loading')),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 38, color: Colors.grey),
            const SizedBox(height: 8),
            Text(
              _error!,
              key: const Key('all-activities-error'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF70777D)),
            ),
            TextButton(
              onPressed: _loadActivities,
              child: const Text('Volver a intentar'),
            ),
          ],
        ),
      );
    }
    if (_activities.isEmpty) {
      return const _EmptyActivities(
        message: 'Aún no has creado actividades.',
        key: Key('all-activities-empty'),
      );
    }

    final activities = _visibleActivities;
    if (activities.isEmpty) {
      return const _EmptyActivities(
        message: 'No hay actividades que coincidan con estos filtros.',
        key: Key('all-activities-no-results'),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 18),
      child: Column(
        children: [
          for (final activity in activities)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildActivityCard(activity),
            ),
        ],
      ),
    );
  }

  Widget _buildActivityCard(PlanifyActivity activity) {
    final style = _activityStyle(activity.category);
    final busy = _busyActivityIds.contains(activity.id);
    final priority = activity.priority ?? 'Media';
    final isReminderEnabled = activity.reminderEnabled == true;

    return Container(
      key: Key('all-activity-card-${activity.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 5,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: style.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(style.icon, size: 23, color: style.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            activity.title,
                            key: Key('all-activity-title-${activity.id}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: activity.isCompleted
                                  ? const Color(0xFF7A8288)
                                  : const Color(0xFF111827),
                              decoration: activity.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        IconButton(
                          key: Key('activity-reminder-${activity.id}'),
                          tooltip: isReminderEnabled
                              ? 'Desactivar recordatorio'
                              : 'Activar recordatorio',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 30,
                            height: 32,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: busy
                              ? null
                              : () => unawaited(_toggleReminder(activity)),
                          icon: Icon(
                            isReminderEnabled
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_none_rounded,
                            size: 21,
                            color: const Color(0xFF111827),
                          ),
                        ),
                        PopupMenuButton<String>(
                          key: Key('all-activity-actions-${activity.id}'),
                          tooltip: 'Opciones de ${activity.title}',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 140),
                          iconSize: 21,
                          onSelected: (action) {
                            if (action == 'edit') {
                              unawaited(_editActivity(activity));
                            } else if (action == 'delete') {
                              unawaited(_deleteActivity(activity));
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text('Editar'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline_rounded, size: 18),
                                  SizedBox(width: 8),
                                  Text('Eliminar'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (activity.description.isNotEmpty)
                      Text(
                        activity.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF454C52),
                        ),
                      ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 15,
                          color: Color(0xFF111827),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            _activityDateTimeLabel(activity.startsAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF454C52),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: _priorityBackground(priority),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.priority_high_rounded,
                      size: 15,
                      color: _priorityColor(priority),
                    ),
                    Text(
                      '$priority prioridad',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _priorityColor(priority),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(
                height: 32,
                child: FilledButton.icon(
                  key: Key('complete-activity-${activity.id}'),
                  onPressed: busy
                      ? null
                      : () => unawaited(_toggleCompleted(activity)),
                  style: FilledButton.styleFrom(
                    backgroundColor: activity.isCompleted
                        ? const Color(0xFF667085)
                        : const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          activity.isCompleted
                              ? Icons.undo_rounded
                              : Icons.check_rounded,
                          size: 17,
                        ),
                  label: Text(
                    activity.isCompleted ? 'Reabrir' : 'Completar',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _activityDateTimeLabel(DateTime date) {
    final time = _timeLabel(date);
    if (_isToday(date)) {
      return 'Hoy - $time';
    }

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    if (date.year == tomorrow.year &&
        date.month == tomorrow.month &&
        date.day == tomorrow.day) {
      return 'Mañana - $time';
    }

    return '${date.day} de ${_months[date.month - 1]} - $time';
  }

  String _timeLabel(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour < 12 ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  Color _priorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'alta':
        return const Color(0xFF382580);
      case 'baja':
        return const Color(0xFF087A3B);
      default:
        return const Color(0xFFBE3455);
    }
  }

  Color _priorityBackground(String priority) {
    switch (priority.toLowerCase()) {
      case 'alta':
        return const Color(0xFFECE8FF);
      case 'baja':
        return const Color(0xFFE0F8EA);
      default:
        return const Color(0xFFFFE1E7);
    }
  }

  _ActivityStyle _activityStyle(String? category) {
    switch (category?.toLowerCase()) {
      case 'estudio':
        return const _ActivityStyle(
          icon: Icons.menu_book_outlined,
          color: Color(0xFF382580),
          background: Color(0xFFEDE9FF),
        );
      case 'trabajo':
        return const _ActivityStyle(
          icon: Icons.work_outline_rounded,
          color: Color(0xFF08A74E),
          background: Color(0xFFE2F8EB),
        );
      case 'personal':
        return const _ActivityStyle(
          icon: Icons.groups_outlined,
          color: Color(0xFF61B7F5),
          background: Color(0xFFE0F4FF),
        );
      default:
        return const _ActivityStyle(
          icon: Icons.event_note_rounded,
          color: Color(0xFFEA8A00),
          background: Color(0xFFFFF1D4),
        );
    }
  }
}

class _EmptyActivities extends StatelessWidget {
  const _EmptyActivities({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 38, 28, 48),
      child: Column(
        children: [
          const Icon(
            Icons.event_note_outlined,
            size: 42,
            color: Color(0xFF62A5D8),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF70777D), fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _ActivityStyle {
  const _ActivityStyle({
    required this.icon,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final Color color;
  final Color background;
}
