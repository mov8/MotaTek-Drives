import 'package:flutter/material.dart';
import '/classes/classes.dart';
import '/models/other_models.dart';
import '/services/services.dart';
import '/theme.dart';
import '/classes/chip_shortcuts.dart';

/// Admin (web only): removes published trips from the server for good.
/// Shown in the SideDrawer from the overflow menu.
class DeleteTripsForm extends StatefulWidget {
  const DeleteTripsForm({super.key});

  @override
  State<DeleteTripsForm> createState() => _DeleteTripsFormState();
}

class _DeleteTripsFormState extends State<DeleteTripsForm> {
  final List<TripSummary> _drives = [];
  late Future<bool> _loaded;
  int selected = 0;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _loaded = _loadTrips();
  }

  Future<bool> _loadTrips() async {
    _drives
      ..clear()
      ..addAll(await getTripSummaries())
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ScreensAppBarBottom(
      heading: 'Remove trips',
      prompt: 'Remove trips permanently from the server',
      textColor: DrivesColours.current.ink,
      content: FutureBuilder<bool>(
        future: _loaded,
        builder: (context, snapshot) => snapshot.hasData
            ? portraitView()
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  /// The trips with what's typed in their title, description or author
  List<TripSummary> get _found {
    final String search = _search.trim().toLowerCase();
    return [
      for (TripSummary trip in _drives)
        if ('${trip.title}\n${trip.subTitle}\n${trip.author}'
            .toLowerCase()
            .contains(search))
          trip
    ];
  }

  Widget portraitView() {
    if (_drives.isEmpty) {
      return const Center(child: Text('There are no published trips.'));
    }
    final List<TripSummary> found = _found;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: TextField(
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            prefixIcon: Icon(Icons.search),
            hintText: 'Search by title, description or author',
          ),
          onChanged: (text) => setState(() => _search = text),
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: found.length,
          itemBuilder: (context, index) => Card(
            key: ValueKey(found[index].uri),
            child: CheckboxListTile(
              title: Text(found[index].title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (found[index].subTitle.trim().isNotEmpty)
                    Text(found[index].subTitle),
                  if (found[index].author.isNotEmpty)
                    Text('by ${found[index].author}'),
                  StarRating(
                      onRatingChanged: (_) {}, rating: found[index].score),
                ],
              ),
              value: found[index].id == 1,
              onChanged: (value) => setState(() {
                found[index].id = value! ? 1 : -1;
                selected += value ? 1 : -1;
              }),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(10),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: ChipShortcuts.forPanel(
            shortcuts: {if (selected > 0) 'r': _confirmDelete},
            child: ActionChip(
              onPressed: selected == 0 ? null : _confirmDelete,
              backgroundColor: Colors.blue,
              disabledColor:
                  Colors.blue.shade200, // until there's something to remove
              avatar: const Icon(Icons.delete, color: Colors.white),
              label: ChipShortcuts.label(
                  'Remove $selected trip${selected == 1 ? '' : 's'}', 'r',
                  style: const TextStyle(fontSize: 18, color: Colors.white)),
            ),
          ),
        ),
      ),
    ]);
  }

  /// There's no undo - the trips, their routes, points of interest and
  /// images all go
  Future<void> _confirmDelete() async {
    bool? ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $selected trip${selected == 1 ? '' : 's'}?'),
        content: SingleChildScrollView(
          child: Text('${[
            for (TripSummary trip in _drives)
              if (trip.id == 1) trip.title
          ].join('\n')}\n\n'
              'They are deleted from the server, with their routes, points of '
              'interest and photos. This cannot be undone.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await deleteTrips();
  }

  Future<void> deleteTrips() async {
    List<Map<String, String>> items = [
      for (TripSummary trip in _drives)
        if (trip.id == 1) {'delete': "'${trip.uri}'"}
    ];
    bool deleted = items.isNotEmpty && await deleteWebTrip(uriMap: items);
    if (!mounted) return;
    if (deleted) {
      setState(() {
        selected = 0;
        _drives.removeWhere((trip) => trip.id == 1);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("The trips couldn't be removed")));
    }
  }
}
