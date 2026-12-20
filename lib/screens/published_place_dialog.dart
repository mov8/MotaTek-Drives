import 'package:flutter/material.dart';

/// What a tap on a published point of interest or great road's shield shows on
/// Explore: what it is, and a choice to include it in the trip being planned.
/// True if they chose Include. [place] is the shield's properties (see
/// publishedPlacesToGeoJson()); [note] says where a great road would go.
Future<bool> showPublishedPlace(BuildContext context, Map place,
    {String note = ''}) async {
  final bool road = place['kind'] == 'road';
  final String name = '${place['name'] ?? ''}'.trim();
  final String description = '${place['description'] ?? ''}'.trim();
  final String author = '${place['author'] ?? ''}'.trim();
  final int rated = int.tryParse('${place['rated'] ?? 0}') ?? 0;
  final double metres = double.tryParse('${place['distance'] ?? 0}') ?? 0;
  final List<String> facts = [
    road ? 'Great road' : 'Point of interest',
    if (road && metres > 0) '${(metres / 1609.344).toStringAsFixed(1)} miles',
    if (author.isNotEmpty) 'by $author',
  ];
  final bool? include = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(name.isEmpty ? facts.first : name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(facts.join(' · '),
                style: Theme.of(context).textTheme.labelLarge),
            if (rated > 0) ...[
              const SizedBox(height: 4),
              Text('${place['rating'] ?? ''} ($rated)',
                  style: const TextStyle(fontSize: 18)),
            ],
            if (description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(description),
            ],
            if (note.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(note, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Include')),
      ],
    ),
  );
  return include ?? false;
}
