import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'data/person_repo.dart';
import 'data/measurement_repo.dart';
import 'models/person.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ASR Weight Tracker (Step 2)',
      theme: ThemeData(useMaterial3: true),
      home: const DbTestScreen(),
    );
  }
}

class DbTestScreen extends StatefulWidget {
  const DbTestScreen({super.key});

  @override
  State<DbTestScreen> createState() => _DbTestScreenState();
}

class _DbTestScreenState extends State<DbTestScreen> {
  final _personRepo = PersonRepo();
  final _measurementRepo = MeasurementRepo();

  List<Person> _persons = [];
  Person? _selected;

  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();

  bool _loading = true;

  String get today => DateFormat('yyyy-MM-dd').format(DateTime.now());

  @override
  void initState() {
    super.initState();
    _loadPersons();
  }

  Future<void> _loadPersons() async {
    setState(() => _loading = true);
    final people = await _personRepo.getAllPersons();
    setState(() {
      _persons = people;
      _selected = people.isNotEmpty ? people.first : null;
      _loading = false;
    });
  }

  double? _calcBmi(double weightKg, double? heightM) {
    if (heightM == null || heightM <= 0) return null;
    return weightKg / (heightM * heightM);
  }

  Future<void> _saveWeight() async {
    final person = _selected;
    if (person == null) return;

    final weight = double.tryParse(_weightCtrl.text.trim());
    if (weight == null || weight <= 0) {
      _snack('Enter a valid weight (e.g., 70.5)');
      return;
    }

    final bmi = _calcBmi(weight, person.heightM);

    await _measurementRepo.saveDailyWeight(
      personId: person.id,
      date: today,
      weightKg: weight,
      bmi: bmi,
    );

    _snack('Done ✅ Saved ${person.fullName} - $weight kg (date $today)');
    setState(() {}); // refresh today list
  }

  Future<void> _updateHeight() async {
    final person = _selected;
    if (person == null) return;

    final height = double.tryParse(_heightCtrl.text.trim());
    if (height == null || height <= 0) {
      _snack('Enter a valid height in meters (e.g., 1.72)');
      return;
    }

    await _personRepo.updateHeight(personId: person.id, heightM: height);

    // reload persons to update UI
    await _loadPersons();
    _snack('Height updated ✅');
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('DB Test (Step 2)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButtonFormField<Person>(
              value: _selected,
              items: _persons
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.fullName)))
                  .toList(),
              onChanged: (val) => setState(() => _selected = val),
              decoration: const InputDecoration(labelText: 'Select Person'),
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _weightCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Weight (kg)',
                hintText: 'e.g., 70.5',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _heightCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Height (m) (optional)',
                      hintText: 'e.g., 1.72',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _updateHeight,
                  child: const Text('Save Height'),
                ),
              ],
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saveWeight,
                child: const Text('Save Today Weight (Overwrite if repeated)'),
              ),
            ),

            const Divider(height: 24),

            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "Today's entries ($today)",
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),

            Expanded(
              child: FutureBuilder(
                future: _measurementRepo.getTodayWithNames(today),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final rows = snap.data as List<Map<String, Object?>>;
                  if (rows.isEmpty) {
                    return const Center(child: Text('No entries yet.'));
                  }

                  return ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final r = rows[i];
                      final name = r['full_name'] as String;
                      final w = (r['weight_kg'] as num).toDouble();
                      final bmi = (r['bmi'] as num?)?.toDouble();
                      return ListTile(
                        title: Text(name),
                        subtitle: Text(bmi == null ? 'Weight: $w kg' : 'Weight: $w kg | BMI: ${bmi.toStringAsFixed(2)}'),
                        trailing: const Icon(Icons.check_circle, color: Colors.green),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
