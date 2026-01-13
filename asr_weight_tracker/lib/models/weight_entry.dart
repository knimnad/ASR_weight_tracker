class WeightEntry {
  final int id;
  final String personId;
  final String date; // YYYY-MM-DD
  final double weight;

  WeightEntry({
    required this.id,
    required this.personId,
    required this.date,
    required this.weight,
  });

  factory WeightEntry.fromMap(Map<String, Object?> m) => WeightEntry(
        id: m['id'] as int,
        personId: m['person_id'] as String,
        date: m['date'] as String,
        weight: (m['weight'] as num).toDouble(),
      );
}
