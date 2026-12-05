import 'admin_console_models.dart';

/// RFC 4180-style standings CSV.
///
/// The server already returns standings in rank order; this also sorts by
/// rank so a manual or filtered list cannot change the exported ranking.
String standingsCsv(List<AdminStanding> rows) {
  final ordered = [...rows]
    ..sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      return byRank != 0 ? byRank : a.name.compareTo(b.name);
    });

  final buffer = StringBuffer()..writeln('rank,team,points,energy,imposter');

  for (final row in ordered) {
    buffer.writeln(
      [
        row.rank.toString(),
        _escape(row.name),
        row.points.toString(),
        row.energy.toString(),
        row.isImposter ? 'true' : 'false',
      ].join(','),
    );
  }

  return buffer.toString();
}

String standingsFileName(String eventName) {
  final slug = eventName
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'standings.csv' : '$slug-standings.csv';
}

String _escape(String value) {
  if (!value.contains(RegExp(r'[",\r\n]'))) return value;
  return '"${value.replaceAll('"', '""')}"';
}
