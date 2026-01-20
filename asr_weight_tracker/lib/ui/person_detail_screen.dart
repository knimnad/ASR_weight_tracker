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
  // -----------------------------
  // THEME (matches your new UI)
  // -----------------------------
  static const _bg = Color(0xFFF3F5F7);
  static const _teal = Color(0xFF18D4D0);
  static const _green = Color(0xFF54B65A);

  static const _headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [_teal, _green],
  );

  final _weightRepo = WeightRepo();

  bool _loading = true;
  List<WeightEntry> _history = [];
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
    if (!mounted) return;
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

  Widget _glassCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }

  double? get _latestWeight {
    if (_history.isEmpty) return null;
    // Your history is chronological, so latest is last
    return _history.last.weight;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;

    return Scaffold(
      backgroundColor: _bg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text(
          'Person Details',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: Column(
        children: [
          // ===== Gradient Header (new style) =====
          ClipRRect(
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(28),
              bottomRight: Radius.circular(28),
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                18,
                MediaQuery.of(context).padding.top + 68,
                18,
                18,
              ),
              decoration: const BoxDecoration(gradient: _headerGradient),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Avatar bubble
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.person, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 14),

                  // Name + ID
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Index ${p.id}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.92),
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.name.isEmpty ? '-' : p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Latest weight pill
                  if (_latestWeight != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.20),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withOpacity(0.25)),
                      ),
                      child: Text(
                        '${_latestWeight!.toStringAsFixed(1)} kg',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ===== Body =====
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadHistory,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                      children: [
                        // Filters
                        _glassCard(
                          padding: const EdgeInsets.all(12),
                          child: _FilterRowNew(
                            days: _days,
                            onWeek: () => _setDays(7),
                            onMonth: () => _setDays(30),
                            onYear: () => _setDays(365),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Chart
                        _glassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Weight Trend',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: const Color(0xFF2B2B2B),
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _history.isEmpty
                                    ? 'No data yet'
                                    : 'Last $_days days • ${_history.length} records',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.black.withOpacity(0.55),
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              const SizedBox(height: 14),
                              if (_history.isEmpty)
                                Container(
                                  height: 220,
                                  alignment: Alignment.center,
                                  child: Text(
                                    'No weight data yet',
                                    style: TextStyle(
                                      color: Colors.black.withOpacity(0.55),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              else
                                SizedBox(
                                  height: 280,
                                  child: WeightChart(history: _history),
                                ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Optional: small stats card (nice for UI)
                        _glassCard(
                          child: _StatsRow(
                            latest: _latestWeight,
                            total: _history.length,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ✅ New filter row styled with teal/green
class _FilterRowNew extends StatelessWidget {
  final int days;
  final VoidCallback onYear;
  final VoidCallback onMonth;
  final VoidCallback onWeek;

  const _FilterRowNew({
    required this.days,
    required this.onYear,
    required this.onMonth,
    required this.onWeek,
  });

  static const _teal = Color(0xFF18D4D0);
  static const _green = Color(0xFF54B65A);

  Widget _chip(String text, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: active
              ? const LinearGradient(colors: [_teal, _green])
              : null,
          color: active ? null : const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? Colors.transparent : const Color(0xFFE6E8EB),
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: _teal.withOpacity(0.25),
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
            color: active ? Colors.white : const Color(0xFF2B2B2B),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.filter_alt_outlined, size: 18, color: Color(0xFF2B2B2B)),
        const SizedBox(width: 10),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _chip('WEEK', days == 7, onWeek),
              const SizedBox(width: 10),
              _chip('MONTH', days == 30, onMonth),
              const SizedBox(width: 10),
              _chip('YEAR', days == 365, onYear),
            ],
          ),
        ),
      ],
    );
  }
}

// Optional: small stats card
class _StatsRow extends StatelessWidget {
  final double? latest;
  final int total;

  const _StatsRow({required this.latest, required this.total});

  @override
  Widget build(BuildContext context) {
    Widget item(String label, String value) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.black.withOpacity(0.55),
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF2B2B2B),
                  ),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        item('Latest', latest == null ? '-' : '${latest!.toStringAsFixed(1)} kg'),
        const SizedBox(width: 12),
        item('Records', total.toString()),
      ],
    );
  }
}
