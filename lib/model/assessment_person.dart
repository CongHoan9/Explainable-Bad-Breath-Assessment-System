class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.name,
    required this.relationship,
  });

  final String id;
  final String name;
  final String relationship;

  Map<String, String> toJson() => {
    'id': id,
    'name': name,
    'relationship': relationship,
  };

  static FamilyMember? fromJson(Object? value) {
    if (value case {
      'id': final String id,
      'name': final String name,
      'relationship': final String relationship,
    }) {
      return FamilyMember(id: id, name: name, relationship: relationship);
    }
    return null;
  }
}

class AssessmentPerson {
  const AssessmentPerson({
    required this.name,
    required this.ageGroup,
    required this.gender,
    required this.isSelf,
    required this.confirmedAt,
    this.age,
    this.occupation = '',
    this.address = '',
    this.phone = '',
    this.familyMemberId,
    this.relationship = '',
  });

  final String name;
  final String ageGroup;
  final String gender;
  final bool isSelf;
  final int confirmedAt;
  final int? age;
  final String occupation;
  final String address;
  final String phone;
  final String? familyMemberId;
  final String relationship;

  String get key {
    if (isSelf) return 'self';
    if (familyMemberId != null) return 'family:$familyMemberId';
    String normalize(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final normalizedName = normalize(name);
    return relationship.trim().isEmpty
        ? 'other:$normalizedName|$ageGroup|$gender'
        : 'other:$normalizedName|${normalize(relationship)}';
  }

  String get filterKey => key;
  String get typeLabel => isSelf ? 'Chính chủ' : 'Chụp hộ';
  String get displayLabel => relationship.isEmpty
      ? '$name · $typeLabel'
      : '$name · $relationship · $typeLabel';

  Map<String, Object?> toJson() => {
    'name': name,
    'ageGroup': ageGroup,
    'gender': gender,
    'isSelf': isSelf,
    'confirmedAt': confirmedAt,
    'age': age,
    'occupation': occupation,
    'address': address,
    'phone': phone,
    if (familyMemberId != null) 'familyMemberId': familyMemberId,
    if (relationship.isNotEmpty) 'relationship': relationship,
  };

  static AssessmentPerson? fromJson(Object? value) {
    if (value is! Map ||
        value['name'] is! String ||
        value['isSelf'] is! bool ||
        value['confirmedAt'] is! num) {
      return null;
    }
    return AssessmentPerson(
      name: value['name'] as String,
      ageGroup: value['ageGroup'] as String? ?? '',
      gender: value['gender'] as String? ?? 'unspecified',
      isSelf: value['isSelf'] as bool,
      confirmedAt: (value['confirmedAt'] as num).toInt(),
      age: value['age'] as int?,
      occupation: value['occupation'] as String? ?? '',
      address: value['address'] as String? ?? '',
      phone: value['phone'] as String? ?? '',
      familyMemberId: value['familyMemberId'] as String?,
      relationship: value['relationship'] as String? ?? '',
    );
  }
}
