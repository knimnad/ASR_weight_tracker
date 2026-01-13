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

  @override
  void initState() {
    super.initState();
    _loadPersons();
  }

  Future<void> _loadPersons() async {
    setState(() => _loading = true);
    final persons = await _repo.getAll(); // already sorted by numeric ID
    setState(() {
      _persons = persons;
      _loading = false;
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addPersonDialog() async {
    final res = await showDialog<_AddRes>(
      context: context,
      builder: (_) => const _AddDialog(),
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

  Future<void> _editPersonDialog(Person person) async {
    final idCtrl = TextEditingController(text: person.id);
    final nameCtrl = TextEditingController(text: person.name);

    final res = await showDialog<_EditRes>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Person'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: idCtrl,
              decoration: const InputDecoration(labelText: 'ID (e.g., 220039)'),
              keyboardType: TextInputType.text,
              autofocus: true,
            ),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final newId = idCtrl.text.trim();
              final newName = nameCtrl.text.trim();
              if (newId.isEmpty || newName.isEmpty) {
                _snack('ID and Name are required');
                return;
              }
              Navigator.pop(ctx, _EditRes(newId: newId, newName: newName));
            },
            child: const Text('Save'),
          ),
        ],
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

  void _showActions(Person p) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit'),
              onTap: () async {
                Navigator.pop(ctx);
                await _editPersonDialog(p);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                await _deletePersonConfirm(p);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Persons')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addPersonDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _persons.isEmpty
              ? const Center(child: Text('No persons yet. Add one!'))
              : Column(
                  children: [
                    // Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      child: const Row(
                        children: [
                          SizedBox(width: 34),
                          Expanded(
                            flex: 3,
                            child: Text('ID', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          Expanded(
                            flex: 7,
                            child: Text('Name', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.separated(
                        itemCount: _persons.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final p = _persons[i];
                          final rowNo = i + 1;

                          return InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => PersonDetailScreen(person: p)),
                            ),
                            onLongPress: () => _showActions(p),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 34,
                                    child: Text('$rowNo.', style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(p.id, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ),
                                  Expanded(
                                    flex: 7,
                                    child: Text(
                                      p.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _AddRes {
  final String id;
  final String name;
  _AddRes({required this.id, required this.name});
}

class _AddDialog extends StatefulWidget {
  const _AddDialog();

  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<_AddDialog> {
  final _id = TextEditingController();
  final _name = TextEditingController();
  String? _error;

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
    Navigator.pop(context, _AddRes(id: id, name: name));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Person'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _id,
            decoration: const InputDecoration(labelText: 'ID (e.g., 220039)'),
            autofocus: true,
          ),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}

class _EditRes {
  final String newId;
  final String newName;
  _EditRes({required this.newId, required this.newName});
}
