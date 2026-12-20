import '/classes/push_to_talk.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '/classes/classes.dart';
import '/constants.dart';
import '/models/other_models.dart';
import '/services/services.dart';
import '/tiles/tiles.dart';

/// The trip being planned, as tiles - the same in the BottomDrawer (phone)
/// and the SideDrawer (web): the trip's details, then its points of
/// interest, great road descriptions among them.
///
/// Everything starts closed except what the user has to fill in: the point
/// of interest just added ([openPointOfInterest] - its index in
/// pointsOfInterest - from the Point of interest chip, or the description of
/// a great road just ended), or the trip's details ([openHeader]) when a
/// save needs them. The open tile gets [openKey], so the drawer can scroll
/// to it, and the controller, so the keyboard can be dismissed.
///
/// Under the details of a trip Auto-route suggested, until it's saved: the way
/// back to it, for another route.
List<Widget> tripPlanTiles({
  int openPointOfInterest = -1,
  bool openHeader = false,
  required GlobalKey openKey,
  required TripHeaderController headerController,
  required PointOfInterestController pointOfInterestController,
  required ImageRepository imageRepository,
  required void Function(bool) onHeaderUpdate,
  required void Function(bool) onPointOfInterestUpdate,
  required void Function(int, int) onDelete,
}) {
  CurrentTripItem trip = CurrentTripItem();
  List<Widget> tiles = [
    KeyedSubtree(
      key: openHeader ? openKey : const Key('th1'),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TripHeaderTile(
          // A new tile when it opens - expanded only takes effect then
          key: Key('tht_${openHeader}_${trip.readOnly}'),
          index: 0,
          controller: headerController,
          tripItem: trip,
          expanded: openHeader,
          appState: trip.appState,
          onUpdate: onHeaderUpdate,
        ),
        // part of the first item, so the points of interest keep their places
        if (trip.aiSuggestion && PlannerService().status == PlannerStatus.done)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: FilledButton.tonalIcon(
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Back to Auto-route - try another'),
              onPressed: _showPlanner,
            ),
          ),
      ]),
    ),
  ];
  int listIndex = 1;
  for (int i = 0; i < trip.pointsOfInterest.length; i++) {
    // Waypoints, great road starts, the start and end aren't listed
    if ([12, 14, 17, 18].contains(trip.pointsOfInterest[i].type)) continue;
    bool open = i == openPointOfInterest;
    tiles.add(
      KeyedSubtree(
        key: open ? openKey : Key('poi$i'),
        child: PointOfInterestTile(
          // a new tile when it can be changed, or no longer can
          key: Key('poit_${i}_${open}_${trip.readOnly}'),
          canEdit: !trip.readOnly,
          index: i,
          listIndex: listIndex++,
          expanded: open,
          controller: open ? pointOfInterestController : null,
          pointOfInterest: trip.pointsOfInterest[i],
          imageRepository: imageRepository,
          onUpdate: onPointOfInterestUpdate,
          driveId: trip.uri,
          onDelete: onDelete,
        ),
      ),
    );
  }
  return tiles;
}

void _showPlanner() {
  if (kIsWeb) {
    MapService()
        .sideDrawerController
        ?.setContent(content: BottomDrawerItems.planner);
  } else {
    MapService()
        .bottomDrawerController
        ?.setContent(content: BottomDrawerItems.planner, open: true);
  }
}

/// Where [tripPlanTiles] puts a point of interest's tile in the list
int tripPlanTileIndex(int pointOfInterest) {
  int index = 1; // after the trip's details
  List pointsOfInterest = CurrentTripItem().pointsOfInterest;
  for (int i = 0; i < pointOfInterest && i < pointsOfInterest.length; i++) {
    if (![12, 14, 17, 18].contains(pointsOfInterest[i].type)) index++;
  }
  return index;
}

/// A group drive's drawer, the same in both: first the messages and the
/// walkie-talkie to everyone, then the other participants - who has joined,
/// their car. Tapping one shows their car on the map.
List<Widget> groupTiles() {
  List<Follower> followers = CurrentTripItem().followers;
  return [
    if (GroupDriveService().active) const GroupControls(key: Key('gdc')),
    for (int i = 0; i < followers.length; i++)
      Card(
        key: Key('gdf$i'),
        clipBehavior: Clip.antiAlias,
        child: FollowerTile(
          follower: followers[i],
          index: i,
          onIconClick: (index) async => _showFollower(index),
          onLongPress: _showFollower,
          distance: 0,
          currentPosition: CurrentTripItem().tripValues.position,
        ),
      ),
  ];
}

void _showFollower(int index) {
  List<Follower> followers = CurrentTripItem().followers;
  if (index >= followers.length) return;
  List<double> position = followers[index].position;
  if (position[0] == 0 && position[1] == 0) return; // not reported yet
  MapService().showInView(LatLng(position[1], position[0]));
}

/// A group drive's messages, the latest first - they're sent from the Group
/// drawer (GroupMessageMenu)
List<Widget> tripMessageTiles() {
  // (not now: this is built, and the Messages chip's badge listens)
  Future.microtask(() => GroupDriveService().unread = 0);
  List<TripMessage> messages = CurrentTripItem().tripMessages;
  return [
    if (messages.isEmpty)
      const Card(
        key: Key('gdm-none'),
        child: ListTile(
          title: Text('No messages yet'),
          subtitle: Text('Send one with Message in the Group drawer.'),
        ),
      ),
    for (int i = messages.length - 1; i >= 0; i--)
      Card(
        key: Key('gdm$i'),
        clipBehavior: Clip.antiAlias,
        child: TripMessageTile(
          index: i,
          message: messages[i],
          onEdit: (_) {},
          onSelect: (_) {},
        ),
      ),
  ];
}
