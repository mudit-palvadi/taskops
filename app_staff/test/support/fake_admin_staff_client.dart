import 'package:staff/features/admin/admin_staff_repository.dart';

class FakeAdminStaffClient implements AdminStaffClient {
  FakeAdminStaffClient({
    List<Map<String, dynamic>>? events,
    List<Map<String, dynamic>>? stations,
    List<Map<String, dynamic>>? staff,
  }) : eventsRows =
           events ??
           [
             {'id': 'event-1', 'name': 'Demo Event', 'phase': 'live'},
           ],
       stationRows =
           stations ??
           [
             {
               'id': 'station-1',
               'name': 'Station A',
               'lat': 12.9716,
               'lng': 77.5946,
               'task_id': 'task-1',
               'riddle_md': 'Find the old clock',
               'zone_label': 'Z01',
               'volunteer_count': 1,
             },
             {
               'id': 'station-2',
               'name': 'Station B',
               'lat': 12.9726,
               'lng': 77.5956,
               'task_id': null,
               'riddle_md': null,
               'zone_label': null,
               'volunteer_count': 0,
             },
           ],
       staffRows =
           staff ??
           [
             {
               'id': 'staff-admin',
               'auth_uid': 'auth-admin',
               'email': 'admin@example.com',
               'display_name': 'Admin One',
               'role': 'admin',
               'station_id': null,
               'station_name': null,
               'active': true,
               'created_at': '2026-12-01T10:00:00Z',
             },
             {
               'id': 'staff-vol',
               'auth_uid': 'auth-vol',
               'email': 'vol@example.com',
               'display_name': 'Volunteer One',
               'role': 'volunteer',
               'station_id': 'station-1',
               'station_name': 'Station A',
               'active': true,
               'created_at': '2026-12-01T11:00:00Z',
             },
           ];

  List<Map<String, dynamic>> eventsRows;
  List<Map<String, dynamic>> stationRows;
  List<Map<String, dynamic>> staffRows;

  Object? eventsError;
  Object? stationsError;
  Object? staffError;
  Object? createStationError;
  Object? updateStationError;
  Object? assignError;
  Object? activeError;
  Object? createVolunteerError;
  Object? resetError;
  Object? deleteStationError;
  Object? deleteVolunteerError;

  int createStationCalls = 0;
  int updateStationCalls = 0;
  int deleteStationCalls = 0;
  int assignCalls = 0;
  int activeCalls = 0;
  int createVolunteerCalls = 0;
  int resetCalls = 0;
  int deleteVolunteerCalls = 0;

  String? lastEventId;
  String? lastStationId;
  String? lastName;
  String? lastLat;
  String? lastLng;
  String? lastStaffId;
  String? lastDisplayName;
  String? lastEmail;
  String? lastPassword;
  bool? lastActive;
  bool? lastDeleteTasks;
  String? generatedEmail;
  String? generatedPassword;

  @override
  Future<List<dynamic>> events() async {
    if (eventsError != null) throw eventsError!;
    return eventsRows;
  }

  @override
  Future<List<dynamic>> stations(String eventId) async {
    lastEventId = eventId;
    if (stationsError != null) throw stationsError!;
    return stationRows;
  }

  @override
  Future<Map<String, dynamic>> createStation({
    required String eventId,
    required String name,
    required double lat,
    required double lng,
  }) async {
    createStationCalls++;
    lastEventId = eventId;
    lastName = name;
    lastLat = lat.toString();
    lastLng = lng.toString();
    if (createStationError != null) throw createStationError!;

    final station = <String, dynamic>{
      'id': 'station-${stationRows.length + 1}',
      'name': name,
      'lat': lat,
      'lng': lng,
      'task_id': null,
      'riddle_md': null,
      'zone_label': null,
      'volunteer_count': 0,
    };
    stationRows = [...stationRows, station];
    return station;
  }

  @override
  Future<Map<String, dynamic>> updateStation({
    required String stationId,
    required String name,
    required double lat,
    required double lng,
  }) async {
    updateStationCalls++;
    lastStationId = stationId;
    lastName = name;
    lastLat = lat.toString();
    lastLng = lng.toString();
    if (updateStationError != null) throw updateStationError!;
    return {'id': stationId, 'name': name, 'lat': lat, 'lng': lng};
  }

  @override
  Future<List<dynamic>> staff(String eventId) async {
    lastEventId = eventId;
    if (staffError != null) throw staffError!;
    return staffRows;
  }

  @override
  Future<void> assignStation({
    required String staffId,
    required String stationId,
  }) async {
    assignCalls++;
    lastStaffId = staffId;
    lastStationId = stationId;
    if (assignError != null) throw assignError!;
  }

  @override
  Future<void> deleteStation({
    required String stationId,
    required bool deleteTasks,
  }) async {
    deleteStationCalls++;
    lastStationId = stationId;
    lastDeleteTasks = deleteTasks;
    if (deleteStationError != null) throw deleteStationError!;
    stationRows = [
      for (final station in stationRows)
        if (station['id'] != stationId) station,
    ];
  }

  @override
  Future<void> deleteVolunteer(String staffId) async {
    deleteVolunteerCalls++;
    lastStaffId = staffId;
    if (deleteVolunteerError != null) throw deleteVolunteerError!;
    staffRows = [
      for (final member in staffRows)
        if (member['id'] != staffId) member,
    ];
  }

  @override
  Future<void> setStaffActive({
    required String staffId,
    required bool active,
  }) async {
    activeCalls++;
    lastStaffId = staffId;
    lastActive = active;
    if (activeError != null) throw activeError!;
  }

  @override
  Future<Map<String, dynamic>> createVolunteer({
    required String eventId,
    required String displayName,
    required String stationId,
    String? email,
    String? password,
  }) async {
    createVolunteerCalls++;
    lastEventId = eventId;
    lastDisplayName = displayName;
    lastEmail = email;
    lastPassword = password;
    lastStationId = stationId;
    if (createVolunteerError != null) throw createVolunteerError!;

    final login = email ?? generatedEmail ?? 'volunteer@example.com';
    final resolvedPassword = password ?? generatedPassword ?? 'Generated123';
    String? stationName;
    for (final station in stationRows) {
      if (station['id'] == stationId) stationName = station['name'] as String?;
    }
    final staff = <String, dynamic>{
      'id': 'staff-${staffRows.length + 10}',
      'auth_uid': 'auth-${staffRows.length + 10}',
      'email': login,
      'display_name': displayName,
      'role': 'volunteer',
      'station_id': stationId,
      'station_name': stationName,
      'active': true,
    };
    staffRows = [...staffRows, staff];
    return {'staff': staff, 'email': login, 'password': resolvedPassword};
  }

  @override
  Future<Map<String, dynamic>> resetVolunteerPassword(String staffId) async {
    resetCalls++;
    lastStaffId = staffId;
    if (resetError != null) throw resetError!;
    return {
      'staff_id': staffId,
      'display_name': 'Volunteer One',
      'password': generatedPassword ?? 'Reset123',
    };
  }
}
