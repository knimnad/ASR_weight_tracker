class Person {
  final String id;
  final String name;

  Person({required this.id, required this.name});

  factory Person.fromMap(Map<String, Object?> map) {
    return Person(
      id: map['id'] as String,
      name: map['name'] as String,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
  };
}
