import 'package:flutter_test/flutter_test.dart';
import 'package:staff/domain/staff_identity.dart';

void main() {
  test('maps the staff roles carried in app metadata', () {
    expect(staffRoleFrom('admin'), StaffRole.admin);
    expect(staffRoleFrom('volunteer'), StaffRole.volunteer);
  });

  test('rejects team and unknown roles', () {
    expect(staffRoleFrom('team'), isNull);
    expect(staffRoleFrom(''), isNull);
    expect(staffRoleFrom(null), isNull);
  });
}
