class User {
  final int employeeId;
  final String employeeCode;
  final String firstName;
  final String? lastName;
  final String email;
  final String mobile;
  final String? designation;
  final String? headQtr;
  final String? division;
  final bool isFirstLogin;
  final bool isWebDcrAllowed;
  final bool? canSeeWebOption;
  final String? dcrCadre;
  final bool isNewJoineeGrace;

  User({
    required this.employeeId,
    required this.employeeCode,
    required this.firstName,
    this.lastName,
    required this.email,
    required this.mobile,
    this.designation,
    this.headQtr,
    this.division,
    this.isFirstLogin = false,
    this.isWebDcrAllowed = false,
    this.canSeeWebOption,
    this.dcrCadre,
    this.isNewJoineeGrace = false,
  });

  // Factory: Create User object from JSON
  factory User.fromJson(Map<String, dynamic> json) {
    final bool webAllowed =
        json['is_web_dcr_allowed'] == 1 ||
        json['is_web_dcr_allowed'] == true ||
        json['is_web_dcr_allowed']?.toString() == '1';
    final bool? canSeeWeb = json.containsKey('can_see_web_option') &&
            json['can_see_web_option'] != null
        ? (json['can_see_web_option'] == 1 ||
            json['can_see_web_option'] == true ||
            json['can_see_web_option']?.toString() == '1')
        : null;
    return User(
      employeeId: json['employee_id'] ?? 0,
      employeeCode: json['employee_code'] ?? '',
      firstName: json['first_name'] ?? '',
      lastName: json['last_name'],
      email: json['email'] ?? '',
      mobile: json['mobile'] ?? '',
      designation: json['designation'],
      headQtr: json['head_qtr'],
      division: json['division'] ?? "zf1",
      isFirstLogin: json['is_first_login'] == 1 || json['is_first_login'] == true,
      isWebDcrAllowed: webAllowed,
      canSeeWebOption: canSeeWeb,
      dcrCadre: json['dcr_cadre']?.toString(),
      isNewJoineeGrace:
          json['is_new_joinee_grace'] == 1 ||
          json['is_new_joinee_grace'] == true ||
          json['is_new_joinee_grace']?.toString() == '1',
    );
  }

  // Convert User object to JSON (for saving to Shared Prefs)
  Map<String, dynamic> toJson() {
    return {
      'employee_id': employeeId,
      'employee_code': employeeCode,
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'mobile': mobile,
      'designation': designation,
      'head_qtr': headQtr,
      'division': division,
      'is_web_dcr_allowed': isWebDcrAllowed ? 1 : 0,
      if (canSeeWebOption != null)
        'can_see_web_option': canSeeWebOption! ? 1 : 0,
      if (dcrCadre != null) 'dcr_cadre': dcrCadre,
      'is_new_joinee_grace': isNewJoineeGrace ? 1 : 0,
    };
  }
  
  // Helper to get full name
  String get fullName => lastName != null ? "$firstName $lastName" : firstName;
}