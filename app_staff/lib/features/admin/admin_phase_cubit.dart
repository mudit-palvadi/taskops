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
  });

  final List<AdminEvent> events;
  final String selectedId;
  final bool busy;
  final String? message;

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
                AdminEvent(id: item.id, name: item.name, phase: phase)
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

  String _keepSelection(List<AdminEvent> events, String? wanted) {
    if (events.isEmpty) return '';
    for (final event in events) {
      if (event.id == wanted) return event.id;
    }
    return events.first.id;
  }
}
