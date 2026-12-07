import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_teams_repository.dart';
import 'package:staff/features/admin/admin_teams_screen.dart';
import 'package:staff/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_admin_teams_client.dart';

Future<void> pumpTeams(WidgetTester tester, FakeAdminTeamsClient client) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminTeamsScreen(repository: AdminTeamsRepository(client: client)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists teams with points and imposter state', (tester) async {
    final client = FakeAdminTeamsClient();
    await pumpTeams(tester, client);

    expect(find.text('Blue Team'), findsOneWidget);
    expect(
      find.textContaining('blue team · 120 pts · 4 energy'),
      findsOneWidget,
    );
    expect(find.text('Red Team'), findsOneWidget);
    expect(find.text('Imposter'), findsOneWidget);
    expect(client.eventsCalls, 1);
    expect(client.teamsCalls, 1);
  });

  testWidgets('creates a team and shows the password once', (tester) async {
    final client = FakeAdminTeamsClient();
    await pumpTeams(tester, client);

    await tester.tap(find.byKey(const Key('teams_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('team_name')), 'Green Team');
    await tester.enterText(
      find.byKey(const Key('team_password')),
      'GreenPass1',
    );
    await tester.tap(find.byKey(const Key('team_create_submit')));
    await tester.pumpAndSettle();

    expect(client.createCalls, 1);
    expect(client.lastName, 'Green Team');
    expect(client.lastPassword, 'GreenPass1');
    expect(client.lastColor, '#3FA9F5');
    expect(find.byKey(const Key('one_time_password')), findsOneWidget);
    expect(find.text('GreenPass1'), findsOneWidget);
    expect(find.text('Green Team'), findsWidgets);

    await tester.tap(find.byKey(const Key('one_time_password_done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('one_time_password')), findsNothing);
  });

  testWidgets('resets a team state after confirmation', (tester) async {
    final client = FakeAdminTeamsClient();
    await pumpTeams(tester, client);

    await tester.tap(find.byKey(const Key('team_state_team-1')));
    await tester.pumpAndSettle();

    expect(find.text('Reset Blue Team?'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('team_state_energy')), '42');
    await tester.enterText(
      find.byKey(const Key('team_state_confirm')),
      'Blue Team',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('team_state_submit')));
    await tester.pumpAndSettle();

    expect(client.stateResetCalls, 1);
    expect(client.lastStartingEnergy, 42);
    expect(client.lastStateConfirm, 'Blue Team');
    expect(find.textContaining('Blue Team reset to 42 energy'), findsOneWidget);
    expect(
      find.textContaining('blue team · 0 pts · 42 energy'),
      findsOneWidget,
    );
  });

  testWidgets('resets a team password and shows it once', (tester) async {
    final client = FakeAdminTeamsClient();
    await pumpTeams(tester, client);

    await tester.tap(find.byKey(const Key('team_reset_team-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('reset_password')),
      'NewPass123',
    );
    await tester.tap(find.byKey(const Key('reset_submit')));
    await tester.pumpAndSettle();

    expect(client.resetCalls, 1);
    expect(client.lastTeamId, 'team-1');
    expect(client.lastPassword, 'NewPass123');
    expect(find.byKey(const Key('one_time_password')), findsOneWidget);
    expect(find.text('NewPass123'), findsOneWidget);
  });

  testWidgets('edits a team name and colour', (tester) async {
    final client = FakeAdminTeamsClient();
    await pumpTeams(tester, client);

    await tester.tap(find.byKey(const Key('team_menu_team-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit details'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Blue Team'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('team_edit_name')),
      'Azure Team',
    );
    await tester.enterText(find.byKey(const Key('team_edit_color')), '#112233');
    await tester.tap(find.byKey(const Key('team_edit_submit')));
    await tester.pumpAndSettle();

    expect(client.updateCalls, 1);
    expect(client.lastName, 'Azure Team');
    expect(client.lastColor, '#112233');
    expect(find.text('Azure Team'), findsOneWidget);
    expect(find.text('Blue Team'), findsNothing);
    expect(find.textContaining('azure team'), findsOneWidget);
  });

  testWidgets('deletes a team after typing its name', (tester) async {
    final client = FakeAdminTeamsClient();
    await pumpTeams(tester, client);

    await tester.tap(find.byKey(const Key('team_menu_team-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete team'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Blue Team?'), findsOneWidget);
    expect(
      find.textContaining('permanently deletes the team login'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('team_delete_confirm')),
      'Blue Team',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('team_delete_submit')));
    await tester.pumpAndSettle();

    expect(client.deleteCalls, 1);
    expect(client.lastDeleteConfirm, 'Blue Team');
    expect(find.text('Blue Team'), findsNothing);
    expect(find.textContaining('Blue Team deleted.'), findsOneWidget);
  });

  testWidgets('maps a duplicate team to a clear error', (tester) async {
    final client = FakeAdminTeamsClient()
      ..createError = const PostgrestException(message: 'team_exists');
    await pumpTeams(tester, client);

    await tester.tap(find.byKey(const Key('teams_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('team_name')), 'Blue Team');
    await tester.enterText(
      find.byKey(const Key('team_password')),
      'AnotherPass',
    );
    await tester.tap(find.byKey(const Key('team_create_submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('teams_action_error')), findsOneWidget);
    expect(find.text('A team with that name already exists.'), findsOneWidget);
  });

  testWidgets('an event failure offers a retry', (tester) async {
    final client = FakeAdminTeamsClient()
      ..eventsError = const PostgrestException(message: 'not_admin');
    await pumpTeams(tester, client);

    expect(find.text('Only an admin can manage teams.'), findsOneWidget);
    expect(find.byKey(const Key('teams_retry')), findsOneWidget);

    client.eventsError = null;
    await tester.tap(find.byKey(const Key('teams_retry')));
    await tester.pumpAndSettle();
    expect(find.text('Blue Team'), findsOneWidget);
  });
}
