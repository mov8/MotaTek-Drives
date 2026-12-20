import 'package:flutter/material.dart';
import '/models/other_models.dart';

class TripMessageTile extends StatefulWidget {
  final TripMessage message;
  final Function(int) onEdit;
  final Function(int) onSelect;

  final int index;
  const TripMessageTile({
    super.key,
    required this.index,
    required this.message,
    required this.onEdit,
    required this.onSelect,
  });

  @override
  State<TripMessageTile> createState() => _TripMessageTileState();
}

class _TripMessageTileState extends State<TripMessageTile> {
  @override
  Widget build(BuildContext context) {
    final TripMessage m = widget.message;
    // the car, as far as it's known - what the others look for on the road
    final String car = [m.carColour, m.manufacturer, m.model]
        .where((part) => part.isNotEmpty)
        .join(' ');
    final String who = [
      if (car.isNotEmpty) car,
      if (m.registration.isNotEmpty) m.registration,
    ].join(' - ');
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      onTap: () => setState(() => widget.onSelect(widget.index)),
      title: Text(m.sender,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (who.isNotEmpty)
            Text(who,
                style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                overflow: TextOverflow.ellipsis),
          Text(m.message,
              style: const TextStyle(fontSize: 16, color: Colors.black)),
        ],
      ),
    );
  }
}
