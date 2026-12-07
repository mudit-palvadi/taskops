import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_campus.dart';
import 'admin_console_models.dart';
import 'admin_staff_repository.dart';
import 'admin_station_location_picker.dart';

enum StaffTab { stations, volunteers }

class AdminStaffScreen extends StatefulWidget {
  const AdminStaffScreen({
    super.key,
    this.repository,
    this.initialTab = StaffTab.stations,
    this.locationPicker,
  });

  final AdminStaffRepository? repository;
  final StaffTab initialTab;
  final StationLocationPicker? locationPicker;

  @override
  State<AdminStaffScreen> createState() => _AdminStaffScreenState();
}

class _AdminStaffScreenState extends State<AdminStaffScreen>
    with SingleTickerProviderStateMixin {
  late final AdminStaffRepository _repository =
      widget.repository ?? AdminStaffRepository();
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.initialTab == StaffTab.stations ? 0 : 1,
  );

  List<AdminEventSummary> _events = const [];
  List<AdminStation> _stations = const [];
  List<AdminStaffRow> _staff = const [];
  String? _eventId;
  String? _error;
  String? _actionError;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    _load();
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTab);
    _tabs.dispose();
    super.dispose();
  }

  void _onTab() {
    if (!_tabs.indexIsChanging && mounted) setState(() {});
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final events = await _repository.events();
      if (!mounted) return;
      final selected = _eventId != null && events.any((e) => e.id == _eventId)
          ? _eventId
          : events.isEmpty
          ? null
          : events.first.id;
      setState(() {
        _events = events;
        _eventId = selected;
      });
      if (selected == null) {
        setState(() => _loading = false);
        return;
      }
      await _loadData(selected, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load staff. Check the connection and try again.';
      });
    }
  }

  Future<void> _loadData(String eventId, {bool showSpinner = true}) async {
    setState(() {
      if (showSpinner) _loading = true;
      _actionError = null;
    });
    try {
      final results = await Future.wait([
        _repository.stations(eventId),
        _repository.staff(eventId),
      ]);
      if (!mounted) return;
      setState(() {
        _stations = results[0] as List<AdminStation>;
        _staff = results[1] as List<AdminStaffRow>;
        _loading = false;
        _error = null;
      });
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load staff. Check the connection and try again.';
      });
    }
  }

  Future<void> _selectEvent(String? eventId) async {
    if (eventId == null || eventId == _eventId) return;
    setState(() => _eventId = eventId);
    await _loadData(eventId);
  }

  Future<void> _editStation([AdminStation? station]) async {
    final eventId = _eventId;
    if (eventId == null || _busy) return;
    final draft = await showDialog<_StationDraft>(
      context: context,
      builder: (context) => _StationDialog(
        station: station,
        locationPicker: widget.locationPicker,
      ),
    );
    if (draft == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      if (station == null) {
        await _repository.createStation(
          eventId: eventId,
          name: draft.name,
          lat: draft.lat,
          lng: draft.lng,
        );
      } else {
        await _repository.updateStation(
          stationId: station.id,
          name: draft.name,
          lat: draft.lat,
          lng: draft.lng,
        );
      }
      if (!mounted) return;
      await _loadData(eventId, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not save the station. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteStation(AdminStation station) async {
    if (_busy) return;
    final hasTasks = station.taskId != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          hasTasks ? 'Delete station and riddles?' : 'Delete station?',
        ),
        content: Text(
          hasTasks
              ? '"${station.name}" and its linked riddles will be deleted. '
                    'Team progress, claims, and session history for those '
                    'riddles are removed. Assigned volunteers are deactivated '
                    'and unassigned. This cannot be undone.'
              : '"${station.name}" will be removed. Any assigned volunteer is '
                    'deactivated and unassigned.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('station_delete_confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(hasTasks ? 'Delete station and riddles' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.deleteStation(
        stationId: station.id,
        deleteTasks: hasTasks,
      );
      if (!mounted) return;
      await _loadData(_eventId!, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not delete the station. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createVolunteer() async {
    final eventId = _eventId;
    if (eventId == null || _busy) return;
    if (_stations.isEmpty) {
      setState(
        () => _actionError = 'Create a station before adding volunteers.',
      );
      return;
    }

    final draft = await showDialog<_VolunteerDraft>(
      context: context,
      builder: (context) => _VolunteerDialog(stations: _stations),
    );
    if (draft == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final created = await _repository.createVolunteer(
        eventId: eventId,
        displayName: draft.displayName,
        stationId: draft.stationId,
        email: draft.email,
        password: draft.password,
      );
      if (!mounted) return;
      await _loadData(eventId, showSpinner: false);
      if (!mounted) return;
      await _showVolunteerPassword(
        title: 'Volunteer created',
        email: created.email,
        password: created.password,
      );
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _actionError = 'Could not create the volunteer. Try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetVolunteerPassword(AdminStaffRow volunteer) async {
    if (_busy) return;
    final confirmed = await _confirm(
      title: 'Reset password?',
      message:
          'A new password is generated for ${volunteer.displayName} and the '
          'old one stops working.',
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final reset = await _repository.resetVolunteerPassword(volunteer.id);
      if (!mounted) return;
      await _showVolunteerPassword(
        title: 'Password reset',
        email: volunteer.email,
        password: reset.password,
      );
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not reset the password. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assignStation(AdminStaffRow volunteer) async {
    if (_busy) return;
    final stationId = await showDialog<String>(
      context: context,
      builder: (context) =>
          _AssignStationDialog(volunteer: volunteer, stations: _stations),
    );
    if (stationId == null || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.assignStation(
        staffId: volunteer.id,
        stationId: stationId,
      );
      if (!mounted) return;
      await _loadData(_eventId!, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not move the volunteer. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteVolunteer(AdminStaffRow volunteer) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete volunteer?'),
        content: Text(
          '${volunteer.displayName} will lose their login and station '
          'assignment permanently. Their scored history stays, but they '
          'cannot sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('staff_delete_confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.deleteVolunteer(volunteer.id);
      if (!mounted) return;
      await _loadData(_eventId!, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not delete the volunteer.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleActive(AdminStaffRow staff) async {
    if (_busy) return;
    final next = !staff.active;
    final confirmed = await _confirm(
      title: next ? 'Activate staff?' : 'Deactivate staff?',
      message: next
          ? '${staff.displayName} can sign in and use their station again.'
          : '${staff.displayName} is signed out immediately and their passcode '
                'is cleared. The last active admin cannot be deactivated.',
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await _repository.setStaffActive(staffId: staff.id, active: next);
      if (!mounted) return;
      await _loadData(_eventId!, showSpinner: false);
    } on AdminConsoleFailure catch (failure) {
      if (!mounted) return;
      setState(() => _actionError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = 'Could not update the staff member.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showVolunteerPassword({
    required String title,
    required String email,
    required String password,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => _VolunteerPasswordDialog(
        title: title,
        email: email,
        password: password,
      ),
    );
  }

  Future<bool?> _confirm({required String title, required String message}) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_staff_action'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stationTab = _tabs.index == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff & stations'),
        actions: [
          IconButton(
            key: const Key('staff_refresh'),
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(key: Key('stations_tab'), text: 'Stations'),
            Tab(key: Key('volunteers_tab'), text: 'Volunteers'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: Key(stationTab ? 'station_create' : 'volunteer_create'),
        onPressed: _busy
            ? null
            : stationTab
            ? () => _editStation()
            : _createVolunteer,
        icon: const Icon(Icons.add),
        label: Text(stationTab ? 'New station' : 'New volunteer'),
      ),
      body: SafeArea(
        child: _loading && _events.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _events.isEmpty
            ? _ErrorState(message: _error!, onRetry: _load)
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _events.isEmpty
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: Text('No events found.'),
                          )
                        : DropdownButtonFormField<String>(
                            key: const Key('staff_event'),
                            initialValue: _eventId,
                            decoration: const InputDecoration(
                              labelText: 'Event',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final event in _events)
                                DropdownMenuItem(
                                  value: event.id,
                                  child: Text(event.name),
                                ),
                            ],
                            onChanged: _busy ? null : _selectEvent,
                          ),
                  ),
                  if (_actionError != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _InlineError(
                        key: const Key('staff_action_error'),
                        message: _actionError!,
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: _InlineError(
                        key: const Key('staff_error'),
                        message: _error!,
                      ),
                    ),
                  Expanded(
                    child: _loading && _stations.isEmpty && _staff.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : TabBarView(
                            controller: _tabs,
                            children: [
                              _StationsTab(
                                stations: _stations,
                                busy: _busy,
                                onEdit: _editStation,
                                onDelete: _deleteStation,
                              ),
                              _VolunteersTab(
                                staff: _staff,
                                busy: _busy,
                                onReset: _resetVolunteerPassword,
                                onAssign: _assignStation,
                                onToggle: _toggleActive,
                                onDelete: _deleteVolunteer,
                              ),
                            ],
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      'Passwords are shown once and never stored in the audit.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _StationsTab extends StatelessWidget {
  const _StationsTab({
    required this.stations,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
  });

  final List<AdminStation> stations;
  final bool busy;
  final ValueChanged<AdminStation> onEdit;
  final ValueChanged<AdminStation> onDelete;

  @override
  Widget build(BuildContext context) {
    if (stations.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No stations yet. Create the first station.'),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        for (final station in stations)
          Card(
            key: Key('station_${station.id}'),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.place_outlined)),
              title: Text(station.name),
              subtitle: Text(
                '${station.zoneLabel ?? 'No zone'} · '
                '${station.volunteerCount} volunteer(s)\n'
                '${station.taskSummary}\n'
                '${station.lat.toStringAsFixed(5)}, '
                '${station.lng.toStringAsFixed(5)}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              isThreeLine: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: Key('station_edit_${station.id}'),
                    tooltip: 'Edit station',
                    onPressed: busy ? null : () => onEdit(station),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    key: Key('station_delete_${station.id}'),
                    tooltip: 'Delete station',
                    color: Theme.of(context).colorScheme.error,
                    onPressed: busy ? null : () => onDelete(station),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _VolunteersTab extends StatelessWidget {
  const _VolunteersTab({
    required this.staff,
    required this.busy,
    required this.onReset,
    required this.onAssign,
    required this.onToggle,
    required this.onDelete,
  });

  final List<AdminStaffRow> staff;
  final bool busy;
  final ValueChanged<AdminStaffRow> onReset;
  final ValueChanged<AdminStaffRow> onAssign;
  final ValueChanged<AdminStaffRow> onToggle;
  final ValueChanged<AdminStaffRow> onDelete;

  @override
  Widget build(BuildContext context) {
    if (staff.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No staff yet. Create the first volunteer.'),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        for (final member in staff)
          Card(
            key: Key('staff_${member.id}'),
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          member.displayName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Chip(
                        label: Text(member.role),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 4),
                      Chip(
                        key: Key('staff_active_${member.id}'),
                        label: Text(member.active ? 'Active' : 'Inactive'),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: member.active
                            ? Colors.green.withValues(alpha: 0.2)
                            : Colors.red.withValues(alpha: 0.2),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(member.email),
                  Text(
                    member.stationName ?? 'No station',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    children: [
                      if (!member.isAdmin)
                        TextButton(
                          key: Key('staff_reset_${member.id}'),
                          onPressed: busy ? null : () => onReset(member),
                          child: const Text('Reset password'),
                        ),
                      if (!member.isAdmin)
                        TextButton(
                          key: Key('staff_assign_${member.id}'),
                          onPressed: busy ? null : () => onAssign(member),
                          child: const Text('Assign station'),
                        ),
                      if (!member.isAdmin)
                        TextButton(
                          key: Key('staff_delete_${member.id}'),
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .error,
                          ),
                          onPressed: busy ? null : () => onDelete(member),
                          child: const Text('Delete'),
                        ),
                      TextButton(
                        key: Key('staff_toggle_${member.id}'),
                        onPressed: busy ? null : () => onToggle(member),
                        child: Text(member.active ? 'Deactivate' : 'Activate'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StationDialog extends StatefulWidget {
  const _StationDialog({this.station, this.locationPicker});

  final AdminStation? station;
  final StationLocationPicker? locationPicker;

  @override
  State<_StationDialog> createState() => _StationDialogState();
}

class _StationDialogState extends State<_StationDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.station?.name ?? '');
  late double _lat;
  late double _lng;

  @override
  void initState() {
    super.initState();
    _lat = widget.station?.lat ?? adminCampusCenterLat;
    _lng = widget.station?.lng ?? adminCampusCenterLng;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final picker = widget.locationPicker ?? showStationLocationPicker;
    final result = await picker(context, StationLocation(lat: _lat, lng: _lng));
    if (!mounted || result == null) return;
    setState(() {
      _lat = result.lat;
      _lng = result.lng;
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context)
        .pop(_StationDraft(name: _name.text.trim(), lat: _lat, lng: _lng));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.station == null ? 'New station' : 'Edit station'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('station_name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Station name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a station name.'
                    : null,
              ),
              const SizedBox(height: 12),
              Text('Station location', style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_lat.toStringAsFixed(6)}, ${_lng.toStringAsFixed(6)}',
                  key: const Key('station_location_value'),
                  style: theme.textTheme.titleSmall,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('station_location_choose'),
                onPressed: _pickLocation,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Choose location on map'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('station_submit'),
          onPressed: _submit,
          child: Text(widget.station == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}

class _VolunteerDialog extends StatefulWidget {
  const _VolunteerDialog({required this.stations});

  final List<AdminStation> stations;

  @override
  State<_VolunteerDialog> createState() => _VolunteerDialogState();
}

class _VolunteerDialogState extends State<_VolunteerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _stationId;

  @override
  void initState() {
    super.initState();
    _stationId = widget.stations.first.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _VolunteerDraft(
        displayName: _name.text.trim(),
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
        password: _password.text.trim().isEmpty ? null : _password.text.trim(),
        stationId: _stationId!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New volunteer'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('volunteer_name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Display name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a display name.'
                    : null,
              ),
              TextFormField(
                key: const Key('volunteer_email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Login email (optional)',
                  helperText: 'A synthetic login is created when blank.',
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return null;
                  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
                      ? null
                      : 'Enter a valid email.';
                },
              ),
              TextFormField(
                key: const Key('volunteer_password'),
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password (optional)',
                  helperText: 'At least 8 characters; blank generates one.',
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return null;
                  return text.length >= 8 ? null : 'Use at least 8 characters.';
                },
              ),
              DropdownButtonFormField<String>(
                key: const Key('volunteer_station'),
                initialValue: _stationId,
                decoration: const InputDecoration(labelText: 'Station'),
                items: [
                  for (final station in widget.stations)
                    DropdownMenuItem(
                      value: station.id,
                      child: Text(station.name),
                    ),
                ],
                onChanged: (value) => setState(() => _stationId = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('volunteer_submit'),
          onPressed: _submit,
          child: const Text('Create volunteer'),
        ),
      ],
    );
  }
}

class _AssignStationDialog extends StatefulWidget {
  const _AssignStationDialog({required this.volunteer, required this.stations});

  final AdminStaffRow volunteer;
  final List<AdminStation> stations;

  @override
  State<_AssignStationDialog> createState() => _AssignStationDialogState();
}

class _AssignStationDialogState extends State<_AssignStationDialog> {
  String? _stationId;

  @override
  void initState() {
    super.initState();
    _stationId = widget.stations.any((s) => s.id == widget.volunteer.stationId)
        ? widget.volunteer.stationId
        : widget.stations.isEmpty
        ? null
        : widget.stations.first.id;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Assign ${widget.volunteer.displayName}'),
      content: DropdownButtonFormField<String>(
        key: const Key('assign_station'),
        initialValue: _stationId,
        decoration: const InputDecoration(labelText: 'Station'),
        items: [
          for (final station in widget.stations)
            DropdownMenuItem(value: station.id, child: Text(station.name)),
        ],
        onChanged: (value) => setState(() => _stationId = value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('assign_submit'),
          onPressed: _stationId == null
              ? null
              : () => Navigator.of(context).pop(_stationId),
          child: const Text('Assign'),
        ),
      ],
    );
  }
}

class _VolunteerPasswordDialog extends StatelessWidget {
  const _VolunteerPasswordDialog({
    required this.title,
    required this.email,
    required this.password,
  });

  final String title;
  final String email;
  final String password;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Login: $email', key: const Key('volunteer_login')),
          const SizedBox(height: 8),
          SelectableText(
            password,
            key: const Key('volunteer_password'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'This password is shown once. Give it to the volunteer now.',
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          key: const Key('copy_volunteer_password'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: password));
            if (!context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Password copied.')));
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
        FilledButton(
          key: const Key('volunteer_password_done'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(color: theme.colorScheme.onErrorContainer),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              key: const Key('staff_error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('staff_retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StationDraft {
  const _StationDraft({
    required this.name,
    required this.lat,
    required this.lng,
  });

  final String name;
  final double lat;
  final double lng;
}

class _VolunteerDraft {
  const _VolunteerDraft({
    required this.displayName,
    required this.stationId,
    this.email,
    this.password,
  });

  final String displayName;
  final String stationId;
  final String? email;
  final String? password;
}
