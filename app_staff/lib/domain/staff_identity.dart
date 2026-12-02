import 'package:equatable/equatable.dart';

/// The role carried in the Supabase user's app metadata.
enum StaffRole { volunteer, admin }

/// Maps a raw `app_metadata.role` to a staff role.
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
    required this.email,
    required this.role,
    required this.displayName,
  });

  final String email;
  final StaffRole role;
  final String displayName;

  @override
  List<Object?> get props => [email, role, displayName];
}
