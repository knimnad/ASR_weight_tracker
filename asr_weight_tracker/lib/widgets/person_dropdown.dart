import 'package:flutter/material.dart';
import '../models/person.dart';

class PersonDropdown extends StatelessWidget {
  final List<Person> persons;
  final Person? selected;
  final ValueChanged<Person?> onChanged;

  const PersonDropdown({
    super.key,
    required this.persons,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<Person>(
      initialValue: selected,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Select Person',
        border: OutlineInputBorder(),
      ),
      items: persons.map((p) {
        return DropdownMenuItem<Person>(
          value: p,
          child: Row(
            children: [
              // ID chip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  p.id,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF2F6FED),
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Name
              Expanded(
                child: Text(
                  p.name.isEmpty ? '(No name)' : p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }
}
