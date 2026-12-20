import 'package:flutter/material.dart';
import '/classes/classes.dart';
import '/services/services.dart';
import '/theme.dart';
import '/classes/chip_shortcuts.dart';

/// Admin (web only): stops a user using Drives. The API disables the
/// account - the email and login are scrambled, so they can't log in -
/// and leaves their published trips, which Remove trips deletes. (It used to
/// offer to remove their trips, points of interest, roads, ratings and
/// groups too, which the API ignored. What happens to a user's data is for
/// the club admin work.)
class DeleteUserForm extends StatefulWidget {
  const DeleteUserForm({super.key});

  @override
  State<DeleteUserForm> createState() => _DeleteUserFormState();
}

class _DeleteUserFormState extends State<DeleteUserForm> {
  late Future<List<Map<String, String>>?> _loaded;
  String _search = '';
  String _email = ''; // the one ticked

  @override
  void initState() {
    super.initState();
    _loaded = _loadUsers();
  }

  /// In alphabetical order of name - or null if they couldn't be fetched
  Future<List<Map<String, String>>?> _loadUsers() async {
    final List<Map<String, String>>? users = await getUsers();
    String sorted(Map<String, String> user) =>
        '${user['name']} ${user['email']}'.trim().toLowerCase();
    users?.sort((a, b) => sorted(a).compareTo(sorted(b)));
    return users;
  }

  @override
  Widget build(BuildContext context) {
    return ScreensAppBarBottom(
      heading: 'Remove user',
      prompt: 'Stop a user using Drives',
      textColor: DrivesColours.current.ink,
      content: FutureBuilder<List<Map<String, String>>?>(
        future: _loaded,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data == null) {
            return const Center(child: Text("The users couldn't be fetched."));
          }
          return _list(snapshot.data!);
        },
      ),
    );
  }

  Widget _list(List<Map<String, String>> users) {
    final String search = _search.trim().toLowerCase();
    final List<Map<String, String>> found = [
      for (var user in users)
        if ('${user['name']}\n${user['email']}'.toLowerCase().contains(search))
          user
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: TextField(
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            prefixIcon: Icon(Icons.search),
            hintText: 'Search by name or email address',
          ),
          onChanged: (text) => setState(() => _search = text),
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: found.length,
          itemBuilder: (context, index) {
            final String email = found[index]['email']!;
            final String name = found[index]['name']!;
            return Card(
              key: ValueKey(email),
              child: CheckboxListTile(
                title: Text(name.isEmpty ? email : name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                subtitle: name.isEmpty ? null : Text(email),
                // one at a time
                value: email == _email,
                onChanged: (value) =>
                    setState(() => _email = value! ? email : ''),
              ),
            );
          },
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(10, 6, 10, 0),
        child:
            Text("Their account is disabled: they can't log in again with this "
                'email. Their published trips stay - remove them with Remove '
                'trips.'),
      ),
      Padding(
        padding: const EdgeInsets.all(10),
        child: ChipShortcuts.forPanel(
          shortcuts: {if (_email.isNotEmpty) 'r': _confirmRemove},
          child: ActionChip(
            onPressed: _email.isEmpty ? null : _confirmRemove,
            backgroundColor: Colors.blue,
            disabledColor:
                Colors.blue.shade200, // until there's someone to remove
            avatar: const Icon(Icons.person_off_outlined, color: Colors.white),
            label: ChipShortcuts.label('Remove user', 'r',
                style: const TextStyle(fontSize: 18, color: Colors.white)),
          ),
        ),
      ),
    ]);
  }

  Future<void> _confirmRemove() async {
    final String email = _email;
    bool? ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $email?'),
        content: const Text("They won't be able to log in to Drives again."),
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
    if (ok != true) return;
    bool removed = await deleteWebUser(uriMap: {'email': email});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(removed
            ? '$email has been removed'
            : "$email couldn't be removed")));
    if (removed) {
      setState(() {
        _email = '';
        _loaded = _loadUsers();
      });
    }
  }
}
