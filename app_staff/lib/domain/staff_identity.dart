import 'package:equatable/equatable.dart';

/// The role carried in the Supabase user's app metadata and the staff row.
enum StaffRole { volunteer, admin }

/// Maps a raw role value to a staff role.
///
/// Team accounts use the same auth table, so anything that is not an explicit
/// staff role is rejected rather than guessed.
StaffRole? staffRoleFrom(Object? value) {
  return switch (value) {
    'admin' => StaffRole.admin,
    'volunteer' => StaffRole.volunteer,
    _ => null,
  };
}

class StaffIdentity extends Equatable {
  const StaffIdentity({
    required this.staffId,
    required this.email,
    required this.role,
    required this.displayName,
    this.stationId,
    this.stationName,
  });

  final String staffId;
  final String email;
  final StaffRole role;
  final String displayName;
  final String? stationId;
  final String? stationName;

  @override
  List<Object?> get props => [
    staffId,
    email,
    role,
    displayName,
    stationId,
    stationName,
  ];
}
