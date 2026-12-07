import 'package:staff/features/admin/admin_teams_repository.dart';

class FakeAdminTeamsClient implements AdminTeamsClient {
  FakeAdminTeamsClient({
    List<Map<String, dynamic>>? events,
    Map<String, List<Map<String, dynamic>>>? teamsByEvent,
  }) : eventsRows =
           events ??
           [
             {'id': 'event-1', 'name': 'Demo Event', 'phase': 'live'},
           ],
       teamsByEvent =
           teamsByEvent ??
           {
             'event-1': [
               {
                 'id': 'team-1',
                 'name': 'Blue Team',
                 'login_name': 'blue team',
                 'color': '#3FA9F5',
                 'points': 120,
                 'energy': 4,
                 'is_imposter': false,
               },
               {
                 'id': 'team-2',
                 'name': 'Red Team',
                 'login_name': 'red team',
                 'color': '#F5A623',
                 'points': 90,
                 'energy': 2,
                 'is_imposter': true,
               },
             ],
           };

  List<Map<String, dynamic>> eventsRows;
  Map<String, List<Map<String, dynamic>>> teamsByEvent;
  Object? eventsError;
  Object? teamsError;
  Object? createError;
  Object? resetError;
  String? generatedEmail;
  String? generatedPassword;

  int eventsCalls = 0;
  int teamsCalls = 0;
  int createCalls = 0;
  int resetCalls = 0;
  String? lastEventId;
  String? lastTeamId;
  String? lastName;
  String? lastPassword;
  String? lastColor;
  String? lastLoginName;

  @override
  Future<List<dynamic>> events() async {
    eventsCalls++;
    if (eventsError != null) throw eventsError!;
    return eventsRows;
  }

  @override
  Future<List<dynamic>> teams(String eventId) async {
    teamsCalls++;
    lastEventId = eventId;
    if (teamsError != null) throw teamsError!;
    return teamsByEvent[eventId] ?? const [];
  }

  @override
  Future<Map<String, dynamic>> createTeam({
    required String eventId,
    required String name,
    required String password,
    required String color,
  }) async {
    createCalls++;
    lastEventId = eventId;
    lastName = name;
    lastPassword = password;
    lastColor = color;
    if (createError != null) throw createError!;

    final id = 'team-${(teamsByEvent[eventId]?.length ?? 0) + 10}';
    final login = name.trim().toLowerCase();
    final team = <String, dynamic>{
      'id': id,
      'name': name,
      'login_name': login,
      'color': color,
      'points': 0,
      'energy': 0,
      'is_imposter': false,
    };
    teamsByEvent.putIfAbsent(eventId, () => []).add(team);
    lastLoginName = login;
    return team;
  }

  @override
  Future<void> resetTeamPassword({
    required String teamId,
    required String password,
  }) async {
    resetCalls++;
    lastTeamId = teamId;
    lastPassword = password;
    if (resetError != null) throw resetError!;
  }

  int stateResetCalls = 0;
  int? lastStartingEnergy;
  String? lastStateConfirm;
  Object? stateResetError;

  @override
  Future<Map<String, dynamic>> resetTeamState({
    required String teamId,
    required int startingEnergy,
    required String confirm,
  }) async {
    stateResetCalls++;
    lastTeamId = teamId;
    lastStartingEnergy = startingEnergy;
    lastStateConfirm = confirm;
    if (stateResetError != null) throw stateResetError!;

    for (final entry in teamsByEvent.entries) {
      for (var i = 0; i < entry.value.length; i++) {
        final team = entry.value[i];
        if (team['id'] == teamId) {
          entry.value[i] = {
            ...team,
            'points': 0,
            'energy': startingEnergy,
            'is_imposter': false,
          };
        }
      }
    }
    return {
      'team_id': teamId,
      'points': 0,
      'energy': startingEnergy,
      'lootboxes_released': 1,
    };
  }

  int updateCalls = 0;
  int deleteCalls = 0;
  Object? updateError;
  Object? deleteError;
  String? lastDeleteConfirm;

  @override
  Future<Map<String, dynamic>> updateTeam({
    required String teamId,
    required String name,
    required String color,
  }) async {
    updateCalls++;
    lastTeamId = teamId;
    lastName = name;
    lastColor = color;
    if (updateError != null) throw updateError!;

    final login = name.trim().toLowerCase();
    for (final entry in teamsByEvent.entries) {
      for (var i = 0; i < entry.value.length; i++) {
        final team = entry.value[i];
        if (team['id'] == teamId) {
          entry.value[i] = {
            ...team,
            'name': name,
            'login_name': login,
            'color': color,
          };
          return entry.value[i];
        }
      }
    }
    return {'id': teamId, 'name': name, 'login_name': login, 'color': color};
  }

  @override
  Future<void> deleteTeam({
    required String teamId,
    required String confirm,
  }) async {
    deleteCalls++;
    lastTeamId = teamId;
    lastDeleteConfirm = confirm;
    if (deleteError != null) throw deleteError!;

    for (final entry in teamsByEvent.entries) {
      entry.value.removeWhere((team) => team['id'] == teamId);
    }
  }
}
