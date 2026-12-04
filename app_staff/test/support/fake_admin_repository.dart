import 'package:staff/features/admin/admin_repository.dart';

class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository({List<AdminEvent>? events})
    : eventsList =
          events ??
          const [AdminEvent(id: 'event-1', name: 'Demo Event', phase: 'live')];

  List<AdminEvent> eventsList;
  AdminFailure? eventsError;
  AdminFailure? setPhaseError;

  int eventsCalls = 0;
  int setPhaseCalls = 0;
  String? lastEventId;
  String? lastPhase;
  String? lastExpectedPhase;

  @override
  Future<List<AdminEvent>> events() async {
    eventsCalls++;
    if (eventsError != null) throw eventsError!;
    return eventsList;
  }

  @override
  Future<void> setPhase(
    String eventId,
    String phase, {
    String? expectedPhase,
  }) async {
    setPhaseCalls++;
    lastEventId = eventId;
    lastPhase = phase;
    lastExpectedPhase = expectedPhase;
    if (setPhaseError != null) throw setPhaseError!;
    eventsList = [
      for (final event in eventsList)
        if (event.id == eventId)
          AdminEvent(id: event.id, name: event.name, phase: phase)
        else
          event,
    ];
  }
}
