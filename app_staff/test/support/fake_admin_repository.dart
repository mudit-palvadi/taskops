import 'package:staff/features/admin/admin_repository.dart';

class FakeAdminRepository implements AdminRepository {
  FakeAdminRepository({List<AdminEvent>? events})
    : eventsList =
          events ??
          const [AdminEvent(id: 'event-1', name: 'Demo Event', phase: 'live')];

  List<AdminEvent> eventsList;
  AdminFailure? eventsError;
  AdminFailure? setPhaseError;
  AdminFailure? resetSlotError;
  bool advanceSlotOnResetError = false;
  bool failEventsAfterReset = false;

  int eventsCalls = 0;
  int setPhaseCalls = 0;
  int resetSlotCalls = 0;
  String? lastEventId;
  String? lastPhase;
  String? lastExpectedPhase;
  DateTime? lastStartsAt;
  int? lastStartingEnergy;
  String? lastConfirm;
  List<AdminSlotArchive> archivesList = const [
    AdminSlotArchive(slotNo: 1, startingEnergy: 100),
  ];
  Map<String, dynamic> archivePayload = const {
    'slot_no': 1,
    'teams': [
      {'name': 'Demo Team', 'points': 50},
    ],
  };

  @override
  Future<List<AdminEvent>> events() async {
    eventsCalls++;
    if (eventsError != null) throw eventsError!;
    if (failEventsAfterReset) {
      failEventsAfterReset = false;
      throw const AdminFailure('The event list is unavailable.');
    }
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
          AdminEvent(
            id: event.id,
            name: event.name,
            phase: phase,
            currentSlot: event.currentSlot,
          )
        else
          event,
    ];
  }

  @override
  Future<Map<String, dynamic>> resetSlot({
    required String eventId,
    required DateTime startsAt,
    required int startingEnergy,
    required String confirm,
  }) async {
    resetSlotCalls++;
    lastEventId = eventId;
    lastStartsAt = startsAt;
    lastStartingEnergy = startingEnergy;
    lastConfirm = confirm;
    if (resetSlotError != null) {
      if (advanceSlotOnResetError) {
        eventsList = [
          for (final item in eventsList)
            if (item.id == eventId)
              AdminEvent(
                id: item.id,
                name: item.name,
                phase: 'lobby',
                currentSlot: item.currentSlot + 1,
              )
            else
              item,
        ];
      }
      throw resetSlotError!;
    }
    final event = eventsList.firstWhere((item) => item.id == eventId);
    eventsList = [
      for (final item in eventsList)
        if (item.id == eventId)
          AdminEvent(
            id: item.id,
            name: item.name,
            phase: 'lobby',
            currentSlot: item.currentSlot + 1,
          )
        else
          item,
    ];
    return {
      'archived_slot': event.currentSlot,
      'next_slot': event.currentSlot + 1,
      'starts_at': startsAt.toIso8601String(),
      'starting_energy': startingEnergy,
    };
  }

  @override
  Future<List<AdminSlotArchive>> slotArchives(String eventId) async {
    return archivesList;
  }

  @override
  Future<Map<String, dynamic>> slotArchive(String eventId, int slotNo) async {
    return archivePayload;
  }
}
