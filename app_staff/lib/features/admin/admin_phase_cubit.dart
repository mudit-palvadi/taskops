import 'package:flutter_bloc/flutter_bloc.dart';

import 'admin_repository.dart';

sealed class AdminPhaseState {
  const AdminPhaseState();
}

class AdminPhaseLoading extends AdminPhaseState {
  const AdminPhaseLoading();
}

class AdminPhaseUnavailable extends AdminPhaseState {
  const AdminPhaseUnavailable(this.message);

  final String message;
}

class AdminPhaseReady extends AdminPhaseState {
  const AdminPhaseReady({
    required this.events,
    required this.selectedId,
    this.busy = false,
    this.message,
    this.notice,
  });

  final List<AdminEvent> events;
  final String selectedId;
  final bool busy;
  final String? message;
  final String? notice;

  AdminEvent? get selected {
    for (final event in events) {
      if (event.id == selectedId) return event;
    }
    return events.isEmpty ? null : events.first;
  }
}

class AdminPhaseCubit extends Cubit<AdminPhaseState> {
  AdminPhaseCubit(this._repository) : super(const AdminPhaseLoading());

  final AdminRepository _repository;
  bool _busy = false;

  Future<void> load() async {
    if (isClosed || _busy) return;
    _busy = true;
    final previous = state is AdminPhaseReady ? state as AdminPhaseReady : null;
    emit(const AdminPhaseLoading());
    try {
      final events = await _repository.events();
      if (isClosed) return;
      final selectedId = _keepSelection(events, previous?.selectedId);
      emit(AdminPhaseReady(events: events, selectedId: selectedId));
    } on AdminFailure catch (error) {
      if (!isClosed) emit(AdminPhaseUnavailable(error.message));
    } catch (_) {
      if (!isClosed) {
        emit(
          const AdminPhaseUnavailable(
            'Could not load events. Check the connection and try again.',
          ),
        );
      }
    } finally {
      _busy = false;
    }
  }

  void select(String eventId) {
    if (isClosed) return;
    final current = state;
    if (current is AdminPhaseReady) {
      emit(
        AdminPhaseReady(
          events: current.events,
          selectedId: eventId,
          message: current.message,
          notice: current.notice,
        ),
      );
    }
  }

  void dismissMessage() {
    if (isClosed) return;
    final current = state;
    if (current is AdminPhaseReady) {
      emit(
        AdminPhaseReady(events: current.events, selectedId: current.selectedId),
      );
    }
  }

  Future<void> setPhase(String phase) async {
    final current = state;
    final event = current is AdminPhaseReady ? current.selected : null;
    if (isClosed || current is! AdminPhaseReady || event == null || _busy) {
      return;
    }

    _busy = true;
    final expectedPhase = event.phase;
    emit(
      AdminPhaseReady(
        events: current.events,
        selectedId: current.selectedId,
        busy: true,
      ),
    );
    try {
      await _repository.setPhase(event.id, phase, expectedPhase: expectedPhase);
      if (isClosed) return;
      emit(
        AdminPhaseReady(
          events: [
            for (final item in current.events)
              if (item.id == event.id)
                AdminEvent(
                  id: item.id,
                  name: item.name,
                  phase: phase,
                  currentSlot: item.currentSlot,
                )
              else
                item,
          ],
          selectedId: current.selectedId,
        ),
      );
    } on AdminFailure catch (error) {
      if (isClosed) return;
      if (error.code == 'phase_changed') {
        try {
          final events = await _repository.events();
          if (isClosed) return;
          emit(
            AdminPhaseReady(
              events: events,
              selectedId: _keepSelection(events, event.id),
              message: error.message,
            ),
          );
          return;
        } catch (_) {
          // Fall through with the stale list and the error message.
        }
      }
      if (!isClosed) {
        emit(
          AdminPhaseReady(
            events: current.events,
            selectedId: current.selectedId,
            message: error.message,
          ),
        );
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          AdminPhaseReady(
            events: current.events,
            selectedId: current.selectedId,
            message: 'Could not change the phase. Try again.',
          ),
        );
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> resetSlot({
    required DateTime startsAt,
    required int startingEnergy,
    required String confirm,
  }) async {
    final ready = state is AdminPhaseReady ? state as AdminPhaseReady : null;
    if (isClosed || ready == null || _busy) return;
    final event = ready.selected;
    if (event == null) return;

    _busy = true;
    emit(
      AdminPhaseReady(
        events: ready.events,
        selectedId: ready.selectedId,
        busy: true,
      ),
    );
    try {
      final result = await _repository.resetSlot(
        eventId: event.id,
        startsAt: startsAt,
        startingEnergy: startingEnergy,
        confirm: confirm,
      );
      if (isClosed) return;

      // The reset is committed. A failed event-list reload must not turn it
      // into an error that invites a second, rejected reset.
      List<AdminEvent>? events;
      try {
        events = await _repository.events();
      } catch (_) {
        // The notice below still carries the archived and next slot numbers.
      }
      if (isClosed) return;
      final archived = result['archived_slot'];
      final next = result['next_slot'];
      emit(
        AdminPhaseReady(
          events: events ?? ready.events,
          selectedId: event.id,
          notice:
              'Slot $archived archived. Slot $next is ready; '
              'start it when you are ready.'
              '${events == null ? ' Refresh the event list to see it.' : ''}',
        ),
      );
    } on AdminFailure catch (error) {
      if (isClosed) return;
      // A timeout or a phase error can hide a reset the server already
      // committed. Reload and confirm before asking the admin to retry.
      if (await _slotAlreadyAdvanced(event)) return;
      if (isClosed) return;
      emit(
        AdminPhaseReady(
          events: ready.events,
          selectedId: ready.selectedId,
          message: error.message,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      if (await _slotAlreadyAdvanced(event)) return;
      if (isClosed) return;
      emit(
        AdminPhaseReady(
          events: ready.events,
          selectedId: ready.selectedId,
          message: 'Could not reset the slot. Try again.',
        ),
      );
    } finally {
      _busy = false;
    }
  }

  /// True when the selected event's slot already advanced, which means an
  /// earlier reset committed even though its response was lost.
  Future<bool> _slotAlreadyAdvanced(AdminEvent event) async {
    try {
      final events = await _repository.events();
      if (isClosed) return false;
      final current = events.where((item) => item.id == event.id).firstOrNull;
      if (current == null || current.currentSlot <= event.currentSlot) {
        return false;
      }
      emit(
        AdminPhaseReady(
          events: events,
          selectedId: event.id,
          notice:
              'Slot ${event.currentSlot} was already archived. '
              'Slot ${current.currentSlot} is ready; start it when you are '
              'ready.',
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<AdminSlotArchive>> slotArchives() {
    final ready = state is AdminPhaseReady ? state as AdminPhaseReady : null;
    final event = ready?.selected;
    if (event == null) return Future.value(const []);
    return _repository.slotArchives(event.id);
  }

  Future<Map<String, dynamic>> slotArchive(int slotNo) {
    final ready = state is AdminPhaseReady ? state as AdminPhaseReady : null;
    final event = ready?.selected;
    if (event == null) return Future.value(const {});
    return _repository.slotArchive(event.id, slotNo);
  }

  String _keepSelection(List<AdminEvent> events, String? wanted) {
    if (events.isEmpty) return '';
    for (final event in events) {
      if (event.id == wanted) return event.id;
    }
    return events.first.id;
  }
}
