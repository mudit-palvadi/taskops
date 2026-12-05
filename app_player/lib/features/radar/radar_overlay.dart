import 'package:equatable/equatable.dart';

/// One team position captured by a radar scan.
class RadarTeamPosition extends Equatable {
  const RadarTeamPosition({
    required this.teamId,
    required this.name,
    required this.color,
    required this.lat,
    required this.lng,
    this.accuracyM,
    this.updatedAt,
  });

  final String teamId;
  final String name;
  final String color;
  final double lat;
  final double lng;
  final double? accuracyM;
  final DateTime? updatedAt;

  @override
  List<Object?> get props => [
    teamId,
    name,
    color,
    lat,
    lng,
    accuracyM,
    updatedAt,
  ];
}

/// Radar results plus the server expiry. The client removes the markers at
/// [expiresAt]; the server row is advisory and is cleaned on the next scan.
class RadarOverlay extends Equatable {
  const RadarOverlay({required this.teams, required this.expiresAt});

  final List<RadarTeamPosition> teams;
  final DateTime expiresAt;

  @override
  List<Object?> get props => [teams, expiresAt];
}
