import 'package:flutter/material.dart';
import '../data/weight_repo.dart';
import '../models/person.dart';
import '../models/weight_entry.dart';
import '../charts/weight_chart.dart';

class PersonDetailScreen extends StatefulWidget {
  final Person person;

  const PersonDetailScreen({super.key, required this.person});

  @override
  State<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends State<PersonDetailScreen> {
  final _weightRepo = WeightRepo();

  bool _loading = true;
  List<WeightEntry> _history = [];

  // optional: week/month/year filters
  int _days = 30;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _loading = true);
    final history = await _weightRepo.historyLastDays(
      personId: widget.person.id,
      days: _days,
    );
    setState(() {
      _history = history;
      _loading = false;
    });
  }

  Future<void> _setDays(int days) async {
    if (_days == days) return;
    setState(() => _days = days);
    await _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA), // light background
      appBar: AppBar(
        title: const Text('Person Details'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadHistory,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _HeaderCard(
                    id: p.id,
                    name: p.name,
                    latestWeight: _history.isNotEmpty ? _history.last.weight : null,
                  ),
                  const SizedBox(height: 14),

                  // Filter buttons (optional)
                  _FilterRow(
                    days: _days,
                    onWeek: () => _setDays(7),
                    onMonth: () => _setDays(30),
                    onYear: () => _setDays(365),
                  ),

                  const SizedBox(height: 14),

                  // Chart card
                  _ChartCard(
                    title: 'Weight Trend',
                    subtitle: _history.isEmpty
                        ? 'No data yet'
                        : 'Last $_days days • ${_history.length} records',
                    child: _history.isEmpty
                        ? const Center(child: Text('No weight data yet'))
                        : SizedBox(
                            height: 280,
                            child: WeightChart(history: _history),
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  final String id;
  final String name;
  final double? latestWeight;

  const _HeaderCard({
    required this.id,
    required this.name,
    required this.latestWeight,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          // Avatar circle with ID initials
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.person, color: Color(0xFF2F6FED), size: 28),
          ),
          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ID $id',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    color: Color(0xFF111827),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),

          // Latest weight chip
          if (latestWeight != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Text(
                '${latestWeight!.toStringAsFixed(1)} kg',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF15803D),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  final int days;
  final VoidCallback onYear;
  final VoidCallback onMonth;
  final VoidCallback onWeek;

  const _FilterRow({
    required this.days,
    required this.onYear,
    required this.onMonth,
    required this.onWeek,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(String text, bool active, VoidCallback onTap) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF2F6FED) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? const Color(0xFF2F6FED) : const Color(0xFFE5E7EB),
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: const Color(0xFF2F6FED).withValues(alpha: 0.25),
                      blurRadius: 14,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [],
          ),
          child: Text(
            text,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: active ? Colors.white : const Color(0xFF111827),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        chip('YEAR', days == 365, onYear),
        const SizedBox(width: 10),
        chip('MONTH', days == 30, onMonth),
        const SizedBox(width: 10),
        chip('WEEK', days == 7, onWeek),
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Color(0xFF111827),
              )),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF6B7280),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
