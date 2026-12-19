enum UserRole { patient, staff }

extension UserRoleX on UserRole {
  String get key => this == UserRole.patient ? 'patient' : 'staff';
  String get label => this == UserRole.patient ? 'Patient' : 'Medical Staff';
}
