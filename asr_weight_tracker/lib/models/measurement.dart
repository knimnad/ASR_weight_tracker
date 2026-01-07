class Measurement {
  final int id;
  final int personId;
  final String date; // YYYY-MM-DD
  final double weightKg;
  final double? bmi;

  Measurement({
    required this.id,
    required this.personId,
    required this.date,
    required this.weightKg,
    this.bmi,
  });

  factory Measurement.fromMap(Map<String, Object?> map) {
    return Measurement(
      id: map['id'] as int,
      personId: map['person_id'] as int,
      date: map['date'] as String,
      weightKg: (map['weight_kg'] as num).toDouble(),
      bmi: (map['bmi'] as num?)?.toDouble(),
    );
  }
}
