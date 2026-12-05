import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_csv.dart';
import 'package:staff/features/admin/admin_console_models.dart';

void main() {
  test('exports a ranked, escaped CSV', () {
    final csv = standingsCsv([
      const AdminStanding(
        rank: 2,
        teamId: 'team-2',
        name: 'Red, "The" Best',
        color: '#F5A623',
        points: 90,
        energy: 2,
        isImposter: true,
      ),
      const AdminStanding(
        rank: 1,
        teamId: 'team-1',
        name: 'Blue Team',
        color: '#3FA9F5',
        points: 120,
        energy: 4,
        isImposter: false,
      ),
    ]);

    expect(
      csv,
      'rank,team,points,energy,imposter\n'
      '1,Blue Team,120,4,false\n'
      '2,"Red, ""The"" Best",90,2,true\n',
    );
  });

  test('quotes newlines and leaves simple values alone', () {
    final csv = standingsCsv([
      const AdminStanding(
        rank: 1,
        teamId: 'team-1',
        name: 'Line\nBreak',
        color: '#3FA9F5',
        points: 1,
        energy: 0,
        isImposter: false,
      ),
      const AdminStanding(
        rank: 2,
        teamId: 'team-2',
        name: 'Plain',
        color: '#3FA9F5',
        points: 0,
        energy: 0,
        isImposter: false,
      ),
    ]);

    expect(csv, contains('1,"Line\nBreak",1,0,false\n'));
    expect(csv, contains('2,Plain,0,0,false\n'));
  });

  test('builds a safe export file name', () {
    expect(
      standingsFileName('Demo Event 2026!'),
      'demo-event-2026-standings.csv',
    );
    expect(standingsFileName('***'), 'standings.csv');
  });
}
