import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_bootstrap.dart';
import 'admin_console_models.dart';

/// Narrow client for the staff and station console.
///
/// Reads are admin RPCs; volunteer auth creation and password resets stay in
/// the `admin-staff` Edge Function because only `service_role` can create auth
/// users.
abstract class AdminStaffClient {
  Future<List<dynamic>> events();

  Future<List<dynamic>> stations(String eventId);

  Future<Map<String, dynamic>> createStation({
    required String eventId,
    required String name,
    required double lat,
    required double lng,
  });

  Future<Map<String, dynamic>> updateStation({
    required String stationId,
    required String name,
    required double lat,
    required double lng,
  });

  Future<void> deleteStation({
    required String stationId,
    required bool deleteTasks,
  });

  Future<List<dynamic>> staff(String eventId);

  Future<void> assignStation({
    required String staffId,
    required String stationId,
  });

  Future<void> setStaffActive({required String staffId, required bool active});

  Future<void> deleteVolunteer(String staffId);

  Future<Map<String, dynamic>> createVolunteer({
    required String eventId,
    required String displayName,
    required String stationId,
    String? email,
    String? password,
  });

  Future<Map<String, dynamic>> resetVolunteerPassword(String staffId);
}

class SupabaseAdminStaffClient implements AdminStaffClient {
  const SupabaseAdminStaffClient();

  @override
  Future<List<dynamic>> events() async {
    final data = await supabaseClient.rpc('rpc_admin_events');
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected event list.',
      );
    }
    return data;
  }

  @override
  Future<List<dynamic>> stations(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_stations',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected station list.',
      );
    }
    return data;
  }

  @override
  Future<Map<String, dynamic>> createStation({
    required String eventId,
    required String name,
    required double lat,
    required double lng,
  }) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_create_station',
      params: {
        'p_event_id': eventId,
        'p_name': name,
        'p_lat': lat,
        'p_lng': lng,
      },
    );
    return _map(data);
  }

  @override
  Future<Map<String, dynamic>> updateStation({
    required String stationId,
    required String name,
    required double lat,
    required double lng,
  }) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_update_station',
      params: {
        'p_station_id': stationId,
        'p_name': name,
        'p_lat': lat,
        'p_lng': lng,
      },
    );
    return _map(data);
  }

  @override
  Future<List<dynamic>> staff(String eventId) async {
    final data = await supabaseClient.rpc(
      'rpc_admin_staff',
      params: {'p_event_id': eventId},
    );
    if (data is! List) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected staff list.',
      );
    }
    return data;
  }

  @override
  Future<void> assignStation({
    required String staffId,
    required String stationId,
  }) async {
    await supabaseClient.rpc(
      'rpc_admin_assign_station',
      params: {'p_staff_id': staffId, 'p_station_id': stationId},
    );
  }

  @override
  Future<void> deleteStation({
    required String stationId,
    required bool deleteTasks,
  }) async {
    await supabaseClient.rpc(
      'rpc_admin_delete_station',
      params: {'p_station_id': stationId, 'p_delete_tasks': deleteTasks},
    );
  }

  @override
  Future<void> setStaffActive({
    required String staffId,
    required bool active,
  }) async {
    await supabaseClient.rpc(
      'rpc_admin_set_staff_active',
      params: {'p_staff_id': staffId, 'p_active': active},
    );
  }

  @override
  Future<void> deleteVolunteer(String staffId) async {
    final response = await supabaseClient.functions.invoke(
      'admin-staff',
      body: {'action': 'delete_volunteer', 'staff_id': staffId},
    );
    _unwrap(response.data);
  }

  @override
  Future<Map<String, dynamic>> createVolunteer({
    required String eventId,
    required String displayName,
    required String stationId,
    String? email,
    String? password,
  }) async {
    final response = await supabaseClient.functions.invoke(
      'admin-staff',
      body: {
        'action': 'create_volunteer',
        'event_id': eventId,
        'display_name': displayName,
        'station_id': stationId,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (password != null && password.trim().isNotEmpty)
          'password': password.trim(),
      },
    );
    return _unwrap(response.data);
  }

  @override
  Future<Map<String, dynamic>> resetVolunteerPassword(String staffId) async {
    final response = await supabaseClient.functions.invoke(
      'admin-staff',
      body: {'action': 'reset_volunteer_password', 'staff_id': staffId},
    );
    return _unwrap(response.data);
  }

  Map<String, dynamic> _map(dynamic data) {
    if (data is! Map) {
      throw const AdminConsoleFailure(
        'The server returned an unexpected response.',
      );
    }
    return data.cast<String, dynamic>();
  }

  Map<String, dynamic> _unwrap(dynamic data) {
    final map = _map(data);
    final error = map['error'];
    if (error != null) {
      throw AdminConsoleFailure(error.toString(), code: error.toString());
    }
    return map;
  }
}

class AdminStaffRepository {
  AdminStaffRepository({AdminStaffClient? client})
    : _client = client ?? const SupabaseAdminStaffClient();

  final AdminStaffClient _client;

  Future<List<AdminEventSummary>> events() async {
    try {
      final rows = await _client.events();
      return rows
          .whereType<Map>()
          .map((row) => AdminEventSummary.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AdminStation>> stations(String eventId) async {
    try {
      final rows = await _client.stations(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminStation.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminStation> createStation({
    required String eventId,
    required String name,
    required double lat,
    required double lng,
  }) async {
    try {
      final row = await _client.createStation(
        eventId: eventId,
        name: name,
        lat: lat,
        lng: lng,
      );
      return AdminStation.fromJson(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<AdminStation> updateStation({
    required String stationId,
    required String name,
    required double lat,
    required double lng,
  }) async {
    try {
      final row = await _client.updateStation(
        stationId: stationId,
        name: name,
        lat: lat,
        lng: lng,
      );
      return AdminStation.fromJson(row);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> deleteStation({
    required String stationId,
    required bool deleteTasks,
  }) async {
    try {
      await _client.deleteStation(
        stationId: stationId,
        deleteTasks: deleteTasks,
      );
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AdminStaffRow>> staff(String eventId) async {
    try {
      final rows = await _client.staff(eventId);
      return rows
          .whereType<Map>()
          .map((row) => AdminStaffRow.fromJson(row.cast<String, dynamic>()))
          .toList();
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> assignStation({
    required String staffId,
    required String stationId,
  }) async {
    try {
      await _client.assignStation(staffId: staffId, stationId: stationId);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> setStaffActive({
    required String staffId,
    required bool active,
  }) async {
    try {
      await _client.setStaffActive(staffId: staffId, active: active);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<void> deleteVolunteer(String staffId) async {
    try {
      await _client.deleteVolunteer(staffId);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<CreatedVolunteer> createVolunteer({
    required String eventId,
    required String displayName,
    required String stationId,
    String? email,
    String? password,
  }) async {
    try {
      final map = await _client.createVolunteer(
        eventId: eventId,
        displayName: displayName,
        stationId: stationId,
        email: email,
        password: password,
      );
      return _createdVolunteer(map);
    } catch (error) {
      throw _failure(error);
    }
  }

  Future<ResetVolunteerPassword> resetVolunteerPassword(String staffId) async {
    try {
      final map = await _client.resetVolunteerPassword(staffId);
      return ResetVolunteerPassword(
        staffId: map['staff_id']?.toString() ?? staffId,
        password: map['password']?.toString() ?? '',
        displayName: map['display_name']?.toString(),
      );
    } catch (error) {
      throw _failure(error);
    }
  }

  CreatedVolunteer _createdVolunteer(Map<String, dynamic> map) {
    final rawStaff = map['staff'];
    final staff = rawStaff is Map
        ? AdminStaffRow.fromJson(rawStaff.cast<String, dynamic>())
        : null;
    return CreatedVolunteer(
      email: map['email']?.toString() ?? staff?.email ?? '',
      password: map['password']?.toString() ?? '',
      staff: staff,
    );
  }

  AdminConsoleFailure _failure(Object error) {
    if (error is AdminConsoleFailure) {
      return _friendly(error.code ?? error.message);
    }
    if (error is PostgrestException) {
      return _friendly(error.message);
    }
    if (error is FunctionException) {
      return _friendly(_functionText(error));
    }
    return const AdminConsoleFailure(
      'Could not reach the server. Check the connection and try again.',
    );
  }

  AdminConsoleFailure _friendly(String raw) {
    const messages = <String, String>{
      'not_admin': 'Only an admin can manage staff and stations.',
      'not_authenticated': 'Your session expired. Sign in again.',
      'event_not_found': 'That event no longer exists.',
      'station_not_found': 'That station no longer exists.',
      'station_exists': 'A station with that name already exists.',
      'station_has_tasks': 'This station still has linked riddles.',
      'station_in_use':
          'That station is referenced by match history and cannot be deleted.',
      'staff_not_found': 'That staff member no longer exists.',
      'staff_not_volunteer': 'Only a volunteer can be assigned a station.',
      'staff_delete_forbidden': 'Only volunteer accounts can be deleted.',
      'staff_station_missing': 'That volunteer has no current station.',
      'station_event_mismatch': 'Pick a station in the same event.',
      'last_admin': 'The last active admin cannot be deactivated.',
      'auth_delete_failed': 'Could not delete the volunteer login. Try again.',
      'staff_delete_failed':
          'The login was removed, but the staff record could not be deleted.',
      'staff_lookup_failed': 'Could not look up that staff member. Try again.',
      'invalid_name': 'Enter a station name.',
      'invalid_latitude': 'Latitude must be between -90 and 90.',
      'invalid_longitude': 'Longitude must be between -180 and 180.',
      'invalid_input': 'Fill in the required fields.',
      'invalid_email': 'Enter a valid email address.',
      'invalid_password': 'Use a password with at least 8 characters.',
      'email_exists': 'That email already has an account.',
      'auth_user_failed': 'Could not create the volunteer login. Try again.',
      'staff_insert_failed': 'Could not save the volunteer. Try again.',
      'password_update_failed': 'Could not reset the password. Try again.',
      'unknown_action': 'The server did not understand that action.',
    };

    for (final entry in messages.entries) {
      if (raw == entry.key || raw.contains(entry.key)) {
        return AdminConsoleFailure(entry.value, code: entry.key);
      }
    }
    return const AdminConsoleFailure(
      'Could not reach the server. Check the connection and try again.',
    );
  }

  String _functionText(FunctionException error) {
    final details = error.details;
    if (details is Map) {
      final map = details.cast<String, dynamic>();
      final code = map['error'] ?? map['message'];
      if (code != null) return code.toString();
    }
    if (details != null) return details.toString();
    return error.toString();
  }
}
