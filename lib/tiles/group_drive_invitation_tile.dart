import 'package:flutter/material.dart';
import '/classes/classes.dart';
import '/constants.dart';
import '/helpers/edit_helpers.dart';
import '/models/models.dart';
import '/services/services.dart';
import 'package:intl/intl.dart';

/// An invitation to a group drive. Opened, it shows the trip, with the
/// buttons to join the drive, answer the invitation or download the trip.
class GroupDriveInvitationTile extends StatefulWidget {
  final EventInvitation eventInvitation;

  /// Join the drive now - the trip on the map
  final VoidCallback onJoin;
  final VoidCallback onDownload;

  /// Accepted (2) or declined (1)
  final ValueChanged<int> onRespond;

  /// Fetches the trip - the API's, unless a test says otherwise
  final Future<MyTripItem> Function(String driveId) fetchTrip;

  const GroupDriveInvitationTile(
      {super.key,
      required this.eventInvitation,
      required this.onJoin,
      required this.onDownload,
      required this.onRespond,
      this.fetchTrip = getMyTrip});

  @override
  State<GroupDriveInvitationTile> createState() =>
      _GroupDriveInvitationTileState();
}

class _GroupDriveInvitationTileState extends State<GroupDriveInvitationTile> {
  static const List<String> _states = [
    'undecided',
    'declined',
    'accepted',
    'joined'
  ];
  final DateFormat _date = DateFormat('d MMM y');

  /// The trip, fetched the first time the tile's opened
  Future<MyTripItem>? _trip;

  void _opened(bool open) {
    if (open && _trip == null) {
      setState(() {
        _trip = widget.fetchTrip(widget.eventInvitation.driveId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final EventInvitation invitation = widget.eventInvitation;
    final TextStyle small =
        labelStyle(context: context, size: 3, color: Colors.black);
    return RrExpansionTile(
      context: context,
      child: ExpansionTile(
        collapsedBackgroundColor: Colors.white,
        backgroundColor: Colors.white,
        shape: const Border(),
        leading: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(inviteIcons[invitation.accepted], size: 26),
            Text(_states[invitation.accepted], style: small),
          ],
        ),
        title: Text(invitation.name,
            style: titleStyle(context: context, color: Colors.black)),
        subtitle: Text(
            'Drive date: ${_date.format(invitation.eventDate)}\n'
            'invited: ${_date.format(invitation.invitationDate)}\n'
            'by: ${invitation.forename} ${invitation.surname}',
            style: small),
        onExpansionChanged: _opened,
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_details(), const SizedBox(height: 10), _buttons()],
      ),
    );
  }

  Widget _details() => FutureBuilder<MyTripItem>(
        future: _trip,
        builder: (context, snapshot) {
          final MyTripItem? trip = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (trip == null || trip.routes.isEmpty) {
            return const Text("The trip's details couldn't be fetched.");
          }
          final TextTheme text = Theme.of(context).textTheme;
          final List<String> highlights = [
            for (PointOfInterest poi in trip.pointsOfInterest)
              if (![12, 14, 16, 17, 18, 19].contains(poi.type) &&
                  poi.name.isNotEmpty)
                poi.name
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${trip.distance.toStringAsFixed(0)} miles',
                  style: text.titleSmall),
              if (trip.subTitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(trip.subTitle,
                      style: text.titleSmall?.copyWith(color: Colors.black)),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Image.network(
                    '$urlDrive/images/${widget.eventInvitation.driveId}/map.png',
                    errorBuilder: (context, error, stack) =>
                        const SizedBox.shrink()),
              ),
              if (trip.body.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(trip.body, style: text.bodyMedium),
                ),
              if (highlights.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('On the way: ${highlights.join(', ')}',
                      style: text.bodyMedium),
                ),
            ],
          );
        },
      );

  Widget _buttons() {
    final int answer = widget.eventInvitation.accepted;
    Widget reply(int state, String label) => OutlinedButton.icon(
          icon: Icon(answer == state ? Icons.check : inviteIcons[state]),
          label: Text(label),
          onPressed: () => widget.onRespond(state),
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      FilledButton.icon(
        icon: const Icon(Icons.directions_car),
        label: const Text('Join drive'),
        onPressed: widget.onJoin,
      ),
      reply(2, 'Accept'),
      reply(1, 'Decline'),
      TextButton.icon(
        icon: const Icon(Icons.download),
        label: const Text('Download'),
        onPressed: widget.onDownload,
      ),
    ]);
  }
}
