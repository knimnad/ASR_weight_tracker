class Person {
  final int id;
  final String fullName;
  final double? heightM;

  Person({required this.id, required this.fullName, this.heightM});

  factory Person.fromMap(Map<String, Object?> map) {
    return Person(
      id: map['id'] as int,
      fullName: map['full_name'] as String,
      heightM: (map['height_m'] as num?)?.toDouble(),
    );
  }
}
