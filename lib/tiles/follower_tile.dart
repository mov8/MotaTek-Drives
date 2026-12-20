import 'dart:math';
import '/classes/initials_button.dart';
import '/classes/push_to_talk.dart';
import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/classes/utilities.dart';
import '/helpers/edit_helpers.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '/constants.dart';
import '/services/group_drive_service.dart';

class FollowerTile extends StatefulWidget {
  final Follower follower;

  final Future<void> Function(int) onIconClick;
  final Function(int) onLongPress;
  final int index;
  final double distance;
  final Point currentPosition;
  const FollowerTile({
    super.key,
    required this.index,
    required this.follower,
    required this.onIconClick,
    required this.onLongPress,
    required this.distance,
    required this.currentPosition,
  });

  @override
  State<FollowerTile> createState() => _FollowerTileState();
}

class _FollowerTileState extends State<FollowerTile> {
  final List<String> _statuses = [
    "(hasn't replied to invitation)",
    '',
    '(accepted but not yet joined)',
    '(has joined)'
  ];

  String _status = '';

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    calcStatus();
    return Material(
      child: ListTile(
        shape:
            ContinuousRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(5, 5, 5, 10),
        title: SizedBox(
          width: MediaQuery.of(context).size.width - 100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 9,
                    child: Text(
                      '${widget.follower.forename} ${widget.follower.surname}',
                      style: headlineStyle(
                          context: context, size: 2, color: Colors.black),
                    ),
                  ),
                  // only the group leader chooses who is tracked
                  if (GroupDriveService().leading &&
                      widget.follower.email != Setup().user.email) ...[
                    Expanded(
                      flex: 2,
                      child: Text(
                        'track',
                        style: textStyle(
                            context: context, size: 3, color: Colors.black),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Checkbox(
                        value: widget.follower.track,
                        onChanged: (value) {
                          setState(
                              () => widget.follower.track = value ?? false);
                          GroupDriveService().trackingChanged();
                        },
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                _status,
                style:
                    textStyle(context: context, size: 2, color: Colors.black),
              ),
            ],
          ),
        ),
        subtitle: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 17, color: Colors.black),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('make: ${widget.follower.manufacturer}'),
            Text('model: ${widget.follower.model}'),
            Text('colour: ${widget.follower.carColour}'),
            Text('registration: ${widget.follower.registration}'),
            if (widget.follower.phoneNumber.isNotEmpty) _phone(),
          ]),
        ),
        // walkie-talkie to this driver alone, once they've joined
        trailing: widget.follower.accepted == 3 &&
                widget.follower.email != Setup().user.email
            ? PushToTalk(to: widget.follower.email)
            : null,
        leading: InitialsButton(
            radius: 20,
            initials: getInitials(
                name: '${widget.follower.forename} ${widget.follower.surname}'),
            onPressed: () => widget.onIconClick(widget.index),
            backgroundColor:
                uiColours.keys.toList()[widget.follower.iconColour]),
        onLongPress: () => widget.onLongPress(widget.index), //() => {},
      ),
    );
  }

  /// Their number - tapped, the phone offers to ring it
  Widget _phone() => InkWell(
        onTap: () => launchUrl(
            Uri(scheme: 'tel', path: widget.follower.phoneNumber),
            mode: LaunchMode.externalApplication),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.phone, size: 20),
            const SizedBox(width: 6),
            Text(widget.follower.phoneNumber,
                style: const TextStyle(decoration: TextDecoration.underline)),
          ]),
        ),
      );

  /// Whether they've joined, and - once their car has reported - how far
  /// away it is
  void calcStatus() {
    if (widget.follower.email == Setup().user.email) {
      _status = '(tracked with this device)';
      return;
    }
    int accepted = widget.follower.accepted;
    _status =
        accepted >= 0 && accepted < _statuses.length ? _statuses[accepted] : '';
    List<double> position = widget.follower.position;
    Point here = widget.currentPosition;
    if ((position[0] == 0 && position[1] == 0) ||
        (here.x == 0 && here.y == 0)) {
      return;
    }
    double distance = Geolocator.distanceBetween(
        here.y.toDouble(), here.x.toDouble(), position[1], position[0]);
    String away = distance > 1000
        ? '${(distance * metersToMiles).toStringAsFixed(1)} miles away'
        : '${distance.round()} metres away';
    _status = _status.isEmpty
        ? '($away)'
        : '${_status.substring(0, _status.length - 1)}, $away)';
  }
}
