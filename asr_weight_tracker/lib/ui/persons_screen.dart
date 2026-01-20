import 'package:flutter/material.dart';
import '../data/person_repo.dart';
import '../models/person.dart';
import 'person_detail_screen.dart';

class PersonsScreen extends StatefulWidget {
  const PersonsScreen({super.key});

  @override
  State<PersonsScreen> createState() => _PersonsScreenState();
}

class _PersonsScreenState extends State<PersonsScreen> {
  final _repo = PersonRepo();
  List<Person> _persons = [];
  bool _loading = true;

  static const _headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF18D4D0),Color(0xFF54B65A)],
  );

  @override
  void initState() {
    super.initState();
    _loadPersons();
  }

  Future<void> _loadPersons() async {
    setState(() => _loading = true);
    final persons = await _repo.getAll();
    setState(() {
      _persons = persons;
      _loading = false;
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ===== Add (Popup) =====
  Future<void> _addPersonDialog() async {
    final res = await showDialog<_AddRes>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _PersonFormDialog(
        title: 'Add Person',
        primaryText: 'Add',
      ),
    );

    if (res == null) return;

    try {
      await _repo.addPerson(id: res.id, name: res.name);
      _snack('Person added');
      await _loadPersons();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''));
    }
  }

  // ===== Edit (Popup) =====
  Future<void> _editPersonDialog(Person person) async {
    final res = await showDialog<_EditRes>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PersonFormDialog(
        title: 'Edit Person',
        primaryText: 'Save',
        initialId: person.id,
        initialName: person.name,
      ),
    );

    if (res == null) return;

    try {
      await _repo.editPerson(oldId: person.id, newId: res.newId, newName: res.newName);
      _snack('Updated');
      await _loadPersons();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''));
    }
  }

  Future<void> _deletePersonConfirm(Person person) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Person'),
        content: Text('Delete "${person.name}"?\nAll weight history will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await _repo.deletePerson(person.id);
      _snack('Deleted');
      await _loadPersons();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''));
    }
  }

  // ===== Bottom sheet actions (Edit/Delete) =====
  void _showActions(Person p) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.15),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit'),
              onTap: () async {
                Navigator.pop(ctx);
                await _editPersonDialog(p);
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                await _deletePersonConfirm(p);
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),

      // Gradient appbar like your image
      appBar: AppBar(
        elevation: 0,
        title: const Text('Persons', style: TextStyle(fontWeight: FontWeight.w800)),
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: _headerGradient)),
      ),

      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFFDCEAFB),
        foregroundColor: const Color(0xFF2E7D32),
        onPressed: _addPersonDialog,
        child: const Icon(Icons.add, size: 30),
      ),

      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _persons.isEmpty
              ? const Center(child: Text('No persons yet. Add one!'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                  itemCount: _persons.length,
                  itemBuilder: (ctx, i) {
                    final p = _persons[i];

                    return _PersonCard(
                      id: p.id,
                      name: p.name,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => PersonDetailScreen(person: p)),
                      ),
                      onEdit: () => _editPersonDialog(p),
                      onLongPress: () => _showActions(p),
                    );
                  },
                ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  final String id;
  final String name;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onLongPress;

  const _PersonCard({
    required this.id,
    required this.name,
    required this.onTap,
    required this.onEdit,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    const labelH = 18.0; // height reserved for the "Index" label line

    final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          color: const Color(0xFF2E7D32),
          fontWeight: FontWeight.w900,
          height: 1.1,
        );

    final idStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w900,
          color: const Color(0xFF222222),
          height: 1.0,
        );

    final nameStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: const Color(0xFF2B2B2B),
          height: 1.0,
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              children: [
                // ✅ Left block: 2 lines (Index + number)
                SizedBox(
                  width: 110, // keeps name column aligned for all rows
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: labelH,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Index', style: labelStyle),
                        ),
                      ),
                      Text(id, style: idStyle),
                    ],
                  ),
                ),

                const SizedBox(width: 14),

                // ✅ Name aligned to the SECOND line (same as number)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: labelH), // pushes name down to number line
                      Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: nameStyle,
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                // Edit button
                InkWell(
                  onTap: onEdit,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Color(0xFF54B65A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.edit, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


// ===== Dialog result models =====
class _AddRes {
  final String id;
  final String name;
  _AddRes({required this.id, required this.name});
}

class _EditRes {
  final String newId;
  final String newName;
  _EditRes({required this.newId, required this.newName});
}

// ===== Custom designed popup dialog (Add/Edit) =====
class _PersonFormDialog extends StatefulWidget {
  final String title;
  final String primaryText;
  final String? initialId;
  final String? initialName;

  const _PersonFormDialog({
    required this.title,
    required this.primaryText,
    this.initialId,
    this.initialName,
  });

  @override
  State<_PersonFormDialog> createState() => _PersonFormDialogState();
}

class _PersonFormDialogState extends State<_PersonFormDialog> {
  late final TextEditingController _id;
  late final TextEditingController _name;
  String? _error;

  @override
  void initState() {
    super.initState();
    _id = TextEditingController(text: widget.initialId ?? '');
    _name = TextEditingController(text: widget.initialName ?? '');
  }

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final id = _id.text.trim();
    final name = _name.text.trim();
    if (id.isEmpty || name.isEmpty) {
      setState(() => _error = 'ID and Name are required');
      return;
    }

    final isEdit = widget.primaryText.toLowerCase() == 'save';
    if (isEdit) {
      Navigator.pop(context, _EditRes(newId: id, newName: name));
    } else {
      Navigator.pop(context, _AddRes(id: id, name: name));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: Colors.white,
        ),
        child: Stack(
          children: [
            // soft wave-ish footer background
            Positioned.fill(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  height: 170,
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
                    gradient: LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [Color(0xFFBFE8C7), Color(0xFFE7F7EA)],
                    ),
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 14),

                  const Text('ID', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  _RoundedField(controller: _id, hint: 'e.g., 220039', autofocus: widget.initialId == null),

                  const SizedBox(height: 14),

                  const Text('Name', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  _RoundedField(controller: _name, hint: 'Person name'),

                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
                  ],

                  const SizedBox(height: 18),

                  Row(
                    children: [
                      Expanded(
                        child: _PillButton(
                          text: 'Cancel',
                          bg: const Color(0xFFDCEFE0),
                          fg: const Color(0xFF2F5F3A),
                          onTap: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _PillButton(
                          text: widget.primaryText,
                          bg: const Color(0xFFF4B63A),
                          fg: Colors.white,
                          onTap: _submit,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundedField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool autofocus;

  const _RoundedField({
    required this.controller,
    required this.hint,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: const Color(0xFFF6F7F9),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  const _PillButton({
    required this.text,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        ),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      ),
    );
  }
}
