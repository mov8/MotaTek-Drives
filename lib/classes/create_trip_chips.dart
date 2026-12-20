import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '/classes/chip_shortcuts.dart';
import '/classes/classes.dart';
import '/services/services.dart';
import '/constants.dart';
import '/routes/routes.dart';
import '/helpers/helpers.dart';
import '/models/models.dart';
import 'package:maplibre_gl/maplibre_gl.dart'; // hide LatLng;
import '/helpers/log.dart' as developer;
import '/theme.dart';

/// PlanPhase is derived from CurrentTripItem() by phaseOf() - it's never stored -
/// so the ActionChips can't get out of step with the trip. It's the only place
/// that tests combinations of TripState, waypoint count and isGoodRoad.
enum PlanPhase {
  idle,
  awaitingFirstWp,
  oneWp,
  routed,
  tracking,
  pausedTracking,
  stoppedTracking,
  loaded,
  following,
  stoppedFollowing,
}

int _waypointCount(CurrentTripItem trip) =>
    trip.routes.isEmpty ? 0 : trip.routes.first.waypoints.length;

/// A tracked trip with nothing in it: no more than its start, a route under
/// 2 points, and no points of interest or great roads of its own (the start
/// and end markers - types 12, 17 and 18 - don't count)
bool nothingTracked(CurrentTripItem trip) =>
    _waypointCount(trip) < 2 &&
    (trip.routes.isEmpty || trip.routes.first.lines.length < 2) &&
    trip.pointsOfInterest.every((poi) => [12, 17, 18].contains(poi.type)) &&
    trip.goodRoads.every((road) => road.waypoints.isEmpty);

/// waypointIndex is set by MapService().getWaypointState() on each onIdle.
/// Also true when the route already ends at that waypoint's point, e.g. it
/// has just been revisited - revisiting it again would add a zero length leg.
bool _overLastWaypoint(CurrentTripItem trip) {
  List<Waypoint> waypoints =
      trip.routes.isEmpty ? [] : trip.routes.first.waypoints;
  int index = trip.waypointIndex;
  if (index < 0 || index >= waypoints.length) return false;
  return index == waypoints.length - 1 ||
      waypoints.last.point == waypoints[index].point;
}

PlanPhase phaseOf(CurrentTripItem trip) {
  switch (trip.tripState) {
    case TripState.tracking:
      return PlanPhase.tracking;
    case TripState.pausedTracking:
      return PlanPhase.pausedTracking;
    case TripState.stoppedTracking:
      return PlanPhase.stoppedTracking;
    case TripState.following:
    case TripState.startFollowing:
      return PlanPhase.following;
    case TripState.stoppedFollowing:
      return PlanPhase.stoppedFollowing;
    case TripState.loaded:
    case TripState.notFollowing:
      return PlanPhase.loaded;
    case TripState.manual:
    case TripState.manualStart:
    case TripState.goodRoadStart:
    case TripState.editing:
      // Great road mode isn't a phase of its own - see resolveChip()
      return switch (_waypointCount(trip)) {
        0 => PlanPhase.awaitingFirstWp,
        1 => PlanPhase.oneWp,
        _ => PlanPhase.routed,
      };
    case TripState.none:
    case TripState.clearing:
      return _waypointCount(trip) == 0 ? PlanPhase.idle : PlanPhase.loaded;
  }
}

/// Every ActionChip that can appear. The method each one calls is defined
/// in CreateTripChips._handlerFor()
enum TripChip {
  createManually('Create manually', Icons.touch_app, 'm'),
  trackDrive('Track drive', Icons.directions_car, 't'),
  // The planner - see PlannerService
  aiAssist('Auto-route', Icons.auto_awesome, 'a'),
  waypoint('Waypoint', Icons.pin_drop, 'w'),
  insertWaypoint('Insert waypoint', Icons.pin_drop, 'i'),
  extendStart('Extend start', Icons.pin_drop, 'x'),
  extendEnd('Extend end', Icons.pin_drop, 'd'),
  extendBoth('Extend start and end', Icons.pin_drop, 'e'),
  removeWaypoint('Remove waypoint', Icons.wrong_location, 'm'),
  revisitWaypoint('Revisit waypoint', Icons.wrong_location, 'v'),
  pointOfInterest('Point of interest', Icons.add_photo_alternate, 'p'),
  // Switches great road mode on - the waypoints added next are great road
  addGreatRoad('Great road mode', Icons.add_road, 'g'),
  editGreatRoad('Edit great road', Icons.edit, 'g'),
  // Editing a route: marks a stretch of it, without waypoints
  greatRoadStart('Great road start', Icons.add_road, 'g'),
  greatRoadFinish('Great road end', Icons.add_road, 'g'),
  greatRoadEnd('Normal road mode', Icons.add_road, 'n'),
  reverseTrip('Reverse trip', Icons.autorenew_outlined, 'r'),
  saveTrip('Save trip', Icons.save, 's'),
  clear('Clear route', Icons.delete, 'c'),
  editRoute('Edit route', Icons.edit, 'e'),
  pauseTracking('Pause tracking', Icons.pause, 'p'),
  continueTracking('Continue tracking', Icons.play_arrow, 'c'),
  endTracking('End tracking', Icons.stop, 'e'),
  follow('Follow drive', Icons.play_arrow, 'f'),
  stopFollowing('Stop following', Icons.stop, 'f'),
  steps('Steps', Icons.timeline, 't'),
  group('Group', Icons.directions_car, 'g'),
  messages('Messages', Icons.chat_outlined, 'm');

  const TripChip(this.label, this.icon, this.shortcut);
  final String label;
  final IconData icon;

  /// On the web, the key that does what clicking the chip does - a letter of
  /// its label, underlined there. No two chips shown together share one.
  final String shortcut;
}

/// The chips offered in each PlanPhase, in display order.
/// resolveChip() then swaps or hides the few that depend on more than the phase.
const Map<PlanPhase, List<TripChip>> chipsForPhase = {
  PlanPhase.idle: [
    TripChip.createManually,
    TripChip.trackDrive,
    TripChip.aiAssist,
  ],
  // Creating a trip, Great road mode is always offered (resolveChip turns it
  // into Normal road mode)
  PlanPhase.awaitingFirstWp: [
    TripChip.waypoint,
    TripChip.addGreatRoad,
    TripChip.clear,
  ],
  PlanPhase.oneWp: [
    TripChip.waypoint,
    TripChip.addGreatRoad,
    TripChip.pointOfInterest,
    TripChip.clear,
  ],
  // (no aiAssist: Auto-route starts a trip - Clear route first)
  PlanPhase.routed: [
    TripChip.waypoint,
    TripChip.pointOfInterest,
    TripChip.addGreatRoad,
    TripChip.reverseTrip,
    TripChip.steps,
    TripChip.saveTrip,
    TripChip.clear,
  ],
  PlanPhase.tracking: [TripChip.pauseTracking, TripChip.endTracking],
  PlanPhase.pausedTracking: [TripChip.continueTracking, TripChip.endTracking],
  PlanPhase.stoppedTracking: [
    TripChip.editRoute,
    TripChip.saveTrip,
    TripChip.clear,
  ],
  // A saved trip, e.g. loaded from My Trips. Group / Messages only show for a
  // group drive, and Save trip once its details have changed (resolveChip)
  PlanPhase.loaded: [
    TripChip.follow,
    TripChip.editRoute,
    TripChip.steps,
    TripChip.saveTrip,
    TripChip.group,
    TripChip.messages,
    TripChip.clear,
  ],
  PlanPhase.following: [
    TripChip.stopFollowing,
    TripChip.steps,
    TripChip.group,
    TripChip.messages,
  ],
  PlanPhase.stoppedFollowing: [
    TripChip.follow,
    TripChip.steps,
    TripChip.group,
    TripChip.messages,
    TripChip.clear,
  ],
};

/// Resolves a listed chip to the chip(s) actually shown:
///   the waypoint chip follows what's under the crosshair (waypointState)
///   highlight, saved and group-drive conditions hide or swap a chip
List<TripChip> resolveChip(TripChip chip, CurrentTripItem trip) =>
    switch (chip) {
      // With 1 waypoint the crosshair is still over it - nothing to revisit
      TripChip.waypoint when trip.isGoodRoad || _waypointCount(trip) < 2 => [
          TripChip.waypoint
        ],
      // Create trip mode only adds waypoints at the end (removed with the
      // ActionBar undo). Revisiting the last waypoint makes no sense - it's
      // under the crosshair straight after it's added.
      TripChip.waypoint when trip.tripState != TripState.editing =>
        trip.waypointState == WaypointState.remove && !_overLastWaypoint(trip)
            ? [TripChip.revisitWaypoint]
            : [TripChip.waypoint],
      // Edit mode
      TripChip.waypoint => switch (trip.waypointState) {
          WaypointState.insert => [TripChip.insertWaypoint],
          WaypointState.extendStart => [TripChip.extendStart],
          WaypointState.extendEnd => [TripChip.extendEnd],
          // A round trip - one chip, moving both ends together (beta: split
          // them again only if testers need to move one on its own)
          WaypointState.extendBoth => [TripChip.extendBoth],
          WaypointState.remove => _overLastWaypoint(trip)
              ? [TripChip.removeWaypoint]
              : [TripChip.removeWaypoint, TripChip.revisitWaypoint],
          _ => [TripChip.waypoint],
        },
      // In great road mode the mode chip switches back - every other chip
      // stays as in normal road mode
      // Marking a stretch of a route being edited: its end, once the
      // crosshair is back on the route
      TripChip.addGreatRoad when trip.greatRoadFrom != null =>
        trip.overRoute ? [TripChip.greatRoadFinish] : [],
      TripChip.addGreatRoad when trip.isGoodRoad => [TripChip.greatRoadEnd],
      TripChip.addGreatRoad
          when trip.highliteActions == HighliteActions.greatRoadHighlighted =>
        [TripChip.editGreatRoad],
      TripChip.addGreatRoad when trip.tripState == TripState.editing =>
        trip.overRoute ? [TripChip.greatRoadStart] : [],
      TripChip.pointOfInterest
          when trip.highliteActions == HighliteActions.waypointHighlited =>
        [],
      TripChip.reverseTrip
          when trip.highliteActions != HighliteActions.waypointHighlited =>
        [],
      TripChip.saveTrip when trip.isSaved => [],
      // e.g. a tracked trip, which hasn't been through the router
      TripChip.steps
          when trip.tripState == TripState.loaded && trip.maneuvers.isEmpty =>
        [],
      TripChip.group || TripChip.messages when trip.groupDriveId.isEmpty => [],
      _ => [chip],
    };

/// CreateTripChips controls the chips in CreateTrip
/// it controls the state of both the trip and the parent
/// defining the trip
/// The aim was to abstract away the code from CreateTrip to a new
/// class that updates CreateTrip and the CurrentTripItem it's manipulating
///

class CreateTripChips extends StatelessWidget {
  final Function(MyTripActions)? onUpdate;
  final CreateTripController? createTripController;
  final Point? position;

  /// Smaller chips, closer together - beside the SideDrawer on the web
  final bool compact;

  CreateTripChips({
    super.key,
    this.createTripController,
    this.position,
    this.onUpdate,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final List<TripChip> shown = shownChips();
    final Widget chips = Align(
      alignment: Alignment.bottomLeft,
      child: Wrap(
        spacing: compact ? 3 : 5,
        runSpacing: compact ? 3 : 0,
        children: [for (final TripChip chip in shown) _actionChip(chip)],
      ),
    );
    if (!kIsWeb) return chips;
    return ChipShortcuts(shortcuts: {
      for (final TripChip chip in shown)
        chip.shortcut: () =>
            chip == TripChip.clear ? _clearByKey(context) : _press(chip)
    }, child: chips);
  }

  List<TripChip> shownChips() {
    final CurrentTripItem trip = CurrentTripItem();
    try {
      return [
        for (final TripChip listed in chipsForPhase[phaseOf(trip)] ?? const [])
          ...resolveChip(listed, trip)
      ];
    } catch (e) {
      developer.log('Error creating ActionChips: ${e.toString()}',
          name: 'error');
    }
    return [];
  }

  /// A key is easily pressed by mistake, so C asks before it clears a trip
  /// with changes that would be lost
  Future<void> _clearByKey(BuildContext context) async {
    final CurrentTripItem trip = CurrentTripItem();
    if (!trip.isSaved && _waypointCount(trip) > 0) {
      bool? sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Clear route?'),
          content: const Text("Anything you haven't saved will be lost.",
              style: TextStyle(fontSize: 18)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep it', style: TextStyle(fontSize: 18))),
            FilledButton(
                autofocus: true,
                onPressed: () => Navigator.pop(context, true),
                child:
                    const Text('Clear route', style: TextStyle(fontSize: 18))),
          ],
        ),
      );
      if (sure != true) return;
    }
    await clear();
  }

  /// The chip, with its hint from the help - `chip.<its name>`
  Widget _actionChip(TripChip chip) {
    return HelpTip(helpKey: 'chip.${chip.name}', child: _chip(chip));
  }

  Widget _chip(TripChip chip) {
    return ActionChip(
      visualDensity: compact
          ? VisualDensity.compact
          : const VisualDensity(horizontal: 0.0, vertical: 0.5),
      backgroundColor: DrivesColours.current.brand,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      // (no underline while a drawer's chip has the key)
      label: ValueListenableBuilder<Set<String>>(
        valueListenable: ChipShortcuts.claimed,
        builder: (context, claimed, _) => Text.rich(
            kIsWeb && !claimed.contains(chip.shortcut)
                ? ChipShortcuts.keyed(_label(chip), chip.shortcut,
                    underline: Colors.white)
                : TextSpan(text: _label(chip)),
            style: TextStyle(fontSize: compact ? 13 : 16, color: Colors.white)),
      ),
      elevation: 10,
      shadowColor: Colors.black,
      onPressed: () => _press(chip),
      avatar: _avatar(chip),
    );
  }

  Widget _avatar(TripChip chip) {
    Icon icon =
        Icon(chip.icon, size: compact ? 16 : 20, color: _iconColour(chip));
    if (chip != TripChip.messages) return icon;
    // messages have come that haven't been read
    return ValueListenableBuilder<int>(
      valueListenable: GroupDriveService().unreadMessages,
      child: icon,
      builder: (context, unread, icon) => Badge.count(
        count: unread,
        isLabelVisible: unread > 0,
        offset: const Offset(6, -6),
        child: icon,
      ),
    );
  }

  /// In great road mode the Waypoint chip says the waypoint is great road
  String _label(TripChip chip) =>
      chip == TripChip.waypoint && CurrentTripItem().isGoodRoad
          ? 'Great road waypoint'
          : chip.label;

  Color _iconColour(TripChip chip) {
    bool goodRoad = CurrentTripItem().isGoodRoad;
    return switch (chip) {
      TripChip.greatRoadStart => colourList[Setup().goodRouteColour],
      TripChip.greatRoadFinish => colourList[Setup().routeColour],
      TripChip.waypoint ||
      TripChip.insertWaypoint ||
      TripChip.removeWaypoint ||
      TripChip.revisitWaypoint =>
        colourList[goodRoad ? Setup().goodRouteColour : Setup().routeColour],
      TripChip.addGreatRoad ||
      TripChip.editGreatRoad =>
        colourList[goodRoad ? Setup().routeColour : Setup().goodRouteColour],
      TripChip.greatRoadEnd => colourList[Setup().routeColour],
      TripChip.aiAssist => colourList[Setup().aiRouteColour],
      _ => Colors.white,
    };
  }

  Future<void> _press(TripChip chip) async {
    await _handlerFor(chip)();
    MapService().fabsController?.refresh(); // they follow the mode
  }

  /// No default case - a new TripChip without a method won't compile
  Future<void> Function() _handlerFor(TripChip chip) => switch (chip) {
        TripChip.createManually => addManually,
        TripChip.trackDrive => addAutomatically,
        TripChip.aiAssist => aiAssist,
        TripChip.waypoint || TripChip.insertWaypoint => waypoint,
        TripChip.extendStart => extendStart,
        TripChip.extendEnd => extendEnd,
        TripChip.extendBoth => extendBoth,
        TripChip.removeWaypoint => removeWaypoint,
        TripChip.revisitWaypoint => revisitWaypoint,
        TripChip.pointOfInterest => pointOfInterest,
        TripChip.addGreatRoad => greatRoad,
        TripChip.editGreatRoad => editGreatRoad,
        TripChip.greatRoadStart => greatRoadStart,
        TripChip.greatRoadFinish => greatRoadFinish,
        TripChip.greatRoadEnd => greatRoadEnd,
        TripChip.reverseTrip => reverseTrip,
        TripChip.saveTrip => saveTrip,
        TripChip.clear => clear,
        TripChip.editRoute => editing,
        TripChip.pauseTracking => pauseTracking,
        TripChip.continueTracking => trackRoute,
        TripChip.endTracking => endTracking,
        TripChip.follow => followRoute,
        TripChip.stopFollowing => stopFollowing,
        TripChip.steps => steps,
        TripChip.group => group,
        TripChip.messages => messages,
      };

  /// Each handler awaits its CurrentTripItem().request...() so the chips are
  /// rebuilt after the trip has changed, not before.

  Future<void> addAutomatically() async {
    await CurrentTripItem().requestAddAutomatically();
    MapService().leadingWidgetController.changeWidget(1);
    CurrentTripItem().tripState = TripState.tracking;
    await _executeChipActions(tripActions: MyTripActions.beginTracking);
  }

  Future<void> addManually() async {
    try {
      MapService().leadingWidgetController.changeWidget(1);
    } catch (e) {
      developer.log(
          'Error CreateTripChips().addManually() error: ${e.toString()}',
          name: 'error');
    }
    await CurrentTripItem().requestAddManually();
    await _executeChipActions(tripActions: MyTripActions.startManual);
    // Close enough to place a waypoint exactly
    await MapService().controller?.animateCamera(CameraUpdate.zoomTo(14),
        duration: const Duration(milliseconds: 800));
    // then to where they are - not waited for, as a fix can take a while
    unawaited(MapService().showWhereTripStarts());
  }

  /// Opens AI assist in the drawer - the request, or the trip it suggested
  Future<void> aiAssist() async {
    updateControllers(items: BottomDrawerItems.planner, open: true);
    onUpdate?.call(MyTripActions.none);
  }

  Future<void> clear() async {
    await PlannerService().reset();
    await CurrentTripItem().requestClear();
    CurrentTripItem().waypointState = WaypointState.none;
    MapService().leadingWidgetController.changeWidget(0);
    await _executeChipActions(tripActions: MyTripActions.clearTrip);
  }

  Future<void> editing() async {
    await CurrentTripItem().requestEditing();
    MapService().leadingWidgetController.changeWidget(1);
    await _executeChipActions(tripActions: MyTripActions.editTrip);
  }

  Future<void> extendStart() async {
    await CurrentTripItem().requestExtendStart();
    await _executeChipActions(tripActions: MyTripActions.addWaypoint);
  }

  Future<void> waypoint() async {
    await CurrentTripItem().requestWaypoint();
    if (CurrentTripItem().tripValues.addGoodRoadDetail) {
      await _executeChipActions(tripActions: MyTripActions.addGoodRoadDetails);
    } else {
      await _executeChipActions(tripActions: MyTripActions.addWaypoint);
    }
  }

  Future<void> revisitWaypoint() async {
    await CurrentTripItem().requestRevisitWaypoint();
    await _executeChipActions(tripActions: MyTripActions.revisitWaypoint);
  }

  Future<void> extendEnd() async {
    await CurrentTripItem().requestExtendEnd();
    await _executeChipActions(tripActions: MyTripActions.addWaypoint);
  }

  Future<void> extendBoth() async {
    await CurrentTripItem().requestExtendBoth();
    await _executeChipActions(tripActions: MyTripActions.addWaypoint);
  }

  Future<void> saveTrip() async {
    await _executeChipActions(tripActions: MyTripActions.saveTrip);
  }

  Future<void> removeWaypoint() async {
    await CurrentTripItem().requestRemoveWaypoint();
    await _executeChipActions(tripActions: MyTripActions.deleteWaypoint);
  }

  Future<void> pauseTracking() async {
    CurrentTripItem().requestPauseTracking();
    await _executeChipActions(tripActions: MyTripActions.none);
  }

  Future<void> endTracking() async {
    await CurrentTripItem().requestEndTracking();
    await _executeChipActions(tripActions: MyTripActions.stopTracking);
    // Ended before driving anywhere - Track drive tapped by mistake: Explore
    // goes back to how it was, rather than offering to save a trip that's
    // just its start
    if (nothingTracked(CurrentTripItem())) await clear();
  }

  Future<void> greatRoad() async {
    CurrentTripItem().requestGreatRoad();
    await _executeChipActions(tripActions: MyTripActions.addGoodRoad);
  }

  Future<void> editGreatRoad() async {
    CurrentTripItem().requestEditGreatRoad();
    await _executeChipActions(tripActions: MyTripActions.saveGoodRoad);
  }

  Future<void> greatRoadEnd() async {
    // Only a great road with waypoints gets a description to fill in
    bool described = CurrentTripItem().requestGreatRoadEnd();
    await _executeChipActions(
        tripActions:
            described ? MyTripActions.addGoodRoadDetails : MyTripActions.none);
  }

  Future<void> greatRoadStart() async {
    CurrentTripItem().startGreatRoadStretch();
    MapService().createTripStackController?.refresh(); // the crosshair
    await _executeChipActions(tripActions: MyTripActions.none);
  }

  Future<void> greatRoadFinish() async {
    bool marked = CurrentTripItem().endGreatRoadStretch();
    MapService().createTripStackController?.refresh();
    await _executeChipActions(
        tripActions:
            marked ? MyTripActions.addGoodRoadDetails : MyTripActions.none);
  }

  Future<void> reverseTrip() async {
    await CurrentTripItem().reverseRoute();
    await _executeChipActions(tripActions: MyTripActions.reverseTrip);
  }

  Future<void> pointOfInterest() async {
    await CurrentTripItem().requestPointOfInterest();
    await _executeChipActions(tripActions: MyTripActions.addPointOfInterest);
  }

  Future<void> steps() async {
    await _executeChipActions(tripActions: MyTripActions.showSteps);
  }

  Future<void> group() async {
    CurrentTripItem().requestGroup();
    await _executeChipActions(tripActions: MyTripActions.showGroup);
  }

  Future<void> messages() async {
    CurrentTripItem().requestMessages();
    await _executeChipActions(tripActions: MyTripActions.showMessages);
  }

  void tripData() {
    CurrentTripItem().tripActions = TripActions.none;
    CurrentTripItem().tripValues.setState = true;
    createTripController?.updateValues(values: CurrentTripItem().tripValues);
  }

  Future<void> trackRoute() async {
    await CurrentTripItem().requestTrackRoute();
    await _executeChipActions(tripActions: MyTripActions.track);
  }

  Future<void> followRoute() async {
    await CurrentTripItem().requestFollowRoute();
    await _executeChipActions(tripActions: MyTripActions.follow);
  }

  Future<void> stopFollowing() async {
    await CurrentTripItem().requestStopFollowing();
    await _executeChipActions(tripActions: MyTripActions.stopFollowing);
  }

  Future<void> _executeChipActions(
      {MyTripActions tripActions = MyTripActions.none}) async {
    switch (tripActions) {
      case MyTripActions.beginTracking:
        await MapService().controller!.animateCamera(CameraUpdate.zoomTo(14.2));
        CurrentTripItem().tripState = TripState.tracking;
        setLocationUpdates();
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.none || MyTripActions.addWaypoint:
        // The trip's heading offers Write it for me once there's a route
        if (tripActions == MyTripActions.addWaypoint) _redrawTripDrawer();
        onUpdate!(MyTripActions.none);

        return;

      case MyTripActions.editTrip:
        CurrentTripItem().tripState = TripState.editing;
        _redrawTripDrawer(); // it can be changed now
        MapService().createTripStackController?.refresh();
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.saveTrip:
        _saveTrip();
        MapService().createTripStackController?.refresh();
        onUpdate!(MyTripActions.none);
        MapService().myTripsController?.refresh();
        return;

      case MyTripActions.clearTrip:
        CurrentTripItem().clearAll();
        CurrentTripItem().tripValues.manual();
        CurrentTripItem().tripValues.showTarget = false;
        CurrentTripItem().tripState = TripState.none;
        CurrentTripItem().routes = [];
        // The trip's drawer has nothing to show - its heading stayed open,
        // ready to be typed into
        if (_showing == BottomDrawerItems.trip) {
          updateControllers(items: BottomDrawerItems.trip);
          kIsWeb
              ? MapService().sideDrawerController?.close()
              : MapService().bottomDrawerController?.close();
        }
        MapService().createTripStackController?.refresh();
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.startManual:
        try {
          // A known trip is usually being put in - invite its name and
          // description first. The drawer can be closed to do them later.
          updateControllers(
              items: BottomDrawerItems.trip, open: true, openHeader: true);
          CurrentTripItem().tripValues.manual();
          MapService().createTripStackController?.refresh();
          if (onUpdate != null) {
            onUpdate!(MyTripActions.none);
          }
        } catch (e) {
          developer.log('Error _executeTripActions() ${e.toString()}',
              name: 'error');
        }
        return;

      case MyTripActions.addPointOfInterest:
        // Open at the new point of interest, for its details
        updateControllers(
          items: BottomDrawerItems.trip,
          open: true,
          openPointOfInterest:
              CurrentTripItem().tripValues.pointOfInterestIndex,
        );

        if (onUpdate != null) {
          onUpdate!(MyTripActions.none);
        }

        return;

      case MyTripActions.addGoodRoad:
        CurrentTripItem().isGoodRoad = true;
        onUpdate!(MyTripActions.none);
        return;

      // A great road just ended - open at its description, which like a
      // point of interest needs a description and, ideally, photos
      case MyTripActions.addGoodRoadDetails:
        updateControllers(
          items: BottomDrawerItems.trip,
          open: true,
          openPointOfInterest:
              CurrentTripItem().tripValues.pointOfInterestIndex,
        );
        onUpdate!(MyTripActions.none);

        return;

      case MyTripActions.showSteps:
        updateControllers(items: BottomDrawerItems.maneuvers, open: true);
        CurrentTripItem().tripActions = TripActions.none;
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.showMessages:
        updateControllers(items: BottomDrawerItems.tripMessages, open: true);
        CurrentTripItem().tripActions = TripActions.none;
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.showGroup:
        updateControllers(items: BottomDrawerItems.group, open: true);
        CurrentTripItem().tripActions = TripActions.none;
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.follow:
        // The drawer would only cover the map, so it's put away - on a group
        // drive too, with the participants in it for its handle or the Group
        // chip
        updateControllers(items: BottomDrawerItems.group);
        MapService().sideDrawerController?.close();
        MapService().bottomDrawerController?.close();
        CurrentTripItem().tripActions = TripActions.none;
        setLocationUpdates();
        onUpdate!(MyTripActions.none);

        return;

      case MyTripActions.stopFollowing:
        GroupDriveService().stop(); // the drive's over for this user
        CurrentTripItem().tripValues.pauseStream = true;
        CurrentTripItem().tripState = TripState.stoppedFollowing;
        setLocationUpdates();
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.track:
        setLocationUpdates();
        onUpdate!(MyTripActions.none);
        return;

      case MyTripActions.stopTracking:
        CurrentTripItem().tripValues.stopStream = true;
        CurrentTripItem().tripState = TripState.stoppedTracking;
        setLocationUpdates();
        onUpdate!(MyTripActions.none);
        return;

      default:
        // Keep the drawer's contents current, without opening it - but
        // leave AI assist's panel: adding a place it found as a waypoint
        // replaced it with the trip's points of interest
        if (_showing != BottomDrawerItems.planner) {
          updateControllers(items: BottomDrawerItems.trip);
        }
        CurrentTripItem().tripActions = TripActions.none;
        onUpdate!(MyTripActions.none);
    }
    return;
  }

  /// What the drawer holds - the BottomDrawer's on a phone, the SideDrawer's
  /// on the web
  BottomDrawerItems? get _showing => kIsWeb
      ? MapService().sideDrawerController?.content
      : MapService().bottomDrawerController?.content;

  /// The drawer's trip tiles made again, if they're what it's showing -
  /// whether they can be changed depends on the trip's state
  void _redrawTripDrawer() {
    if (_showing == BottomDrawerItems.trip) {
      updateControllers(items: BottomDrawerItems.trip);
    }
  }

  /// Save trip: a trip with its name, summary and details (Auto-route writes
  /// its own) is saved at once. One without has its heading opened for them -
  /// then the chip, or the heading's button, saves it.
  void _saveTrip() {
    CurrentTripItem().tripActions = TripActions.none;
    if (CurrentTripItem().headerComplete() == 7) {
      FocusManager.instance.primaryFocus?.unfocus();
      _commitSave();
      return;
    }
    // Asked already, and still without them: say what's wanted
    final bool again = PlannerService().saving != null;
    PlannerService().saving = _commitSave;
    again ? PlannerService().refuseSave() : PlannerService().clearRefusal();
    updateControllers(
        items: BottomDrawerItems.trip, open: true, openHeader: true);
  }

  /// Saves the trip, once it's named and described
  Future<void> _commitSave() async {
    PlannerService().saving = null;
    PlannerService().saveProblem = '';
    final bool ai = CurrentTripItem().aiSuggestion;
    if (ai) {
      // The user's trip now - in the route colour, without the other finds,
      // before its picture is taken (it was kept in the AI colour)
      CurrentTripItem().aiSuggestion = false;
      await PlannerService().tripSaved();
      await CurrentTripItem().refreshMap();
    }
    await _createMapImage();
    debugPrint('[_save_] map image done, saving trip ${CurrentTripItem().uri}');
    try {
      CurrentTripItem().imageRepository ??= ImageRepository();
      // My Trips shows "Saved on" - it was never set, so it was blank
      bool firstSave = CurrentTripItem().added.isEmpty;
      if (firstSave) {
        CurrentTripItem().added = dateFormat.format(DateTime.now());
      }
      TripRepository tripRepository = TripRepository();
      await tripRepository.openBox();
      // Awaited so My Trips (refreshed below) reads the trip just saved
      await tripRepository.saveTrip(CurrentTripItem());
      CurrentTripItem().markSaved();
      // its name may be new, or changed
      MapService().webAppBarController?.update();
      MapService().persistentAppBarController?.refresh();
      // Drives counts trips saved, by club - nothing about the trip itself
      if (firstSave) countTripSaved(ai: ai);
      CurrentTripItem().tripState = TripState.loaded;
      CurrentTripItem().tripValues.editing();
      // Nothing can be added now - the crosshair comes back with Edit route
      CurrentTripItem().tripValues.showTarget = false;
      MapService().messageBoxController?.message(message: Warning.tripSaved);
      MapService().myTripsController?.refresh();
      // The drawer shows the trip, closed (the BottomDrawer was closed for the
      // map image)
      updateControllers(items: BottomDrawerItems.trip);
      if (kIsWeb) MapService().sideDrawerController?.close();
      // Saved - the chips follow (Save trip goes); on the web closing the
      // drawer did this, on a phone nothing did
      MapService().createTripStackController?.refresh();
    } catch (e) {
      developer.log('_saveTro() Error saving trip: ${e.toString()}',
          name: 'error');
    }
  }

  void setLocationUpdates() async {
    try {
      if (CurrentTripItem().tripValues.pauseStream) {
        PositionService().pause();
        CurrentTripItem().tripValues.resumeStream = true;
        CurrentTripItem().tripValues.pauseStream = false;
      } else if (CurrentTripItem().tripValues.resumeStream) {
        PositionService().resume();
        CurrentTripItem().tripValues.resumeStream = false;
      } else {
        if (CurrentTripItem().tripValues.streamFinished) {
          PositionService().cancel();
        }
        if (CurrentTripItem().debugging) {
          // Replays a route as positions instead of reading the GPS:
          // debuggingRoute names a saved trip to replay - needed for tracking,
          // which starts with no route. Empty replays the current trip, e.g.
          // the one being followed.
          if (CurrentTripItem().debuggingRoute.isEmpty) {
            PositionService()
                .InitialiseDebugging(routes: CurrentTripItem().routes);
          } else {
            MyTripItem debugMyTripItem =
                await loadSavedTrip(title: CurrentTripItem().debuggingRoute) ??
                    MyTripItem();
            if (debugMyTripItem.routes.isNotEmpty) {
              PositionService()
                  .InitialiseDebugging(routes: debugMyTripItem.routes);
            }
          }

          // _positionStream.
        } else {
          try {
            PositionService().Initialise();
          } catch (e) {
            debugPrint('Error getting stream ${e.toString()}');
          }
        }
        CurrentTripItem().tripValues.streamStarted = true;
        CurrentTripItem().tripValues.streamFinished = false;
        CurrentTripItem().tripValues.lastPosition = Point(0, 0);
        CurrentTripItem().tripValues.startPosition = Point(0, 0);
        CurrentTripItem().tripValues.position = Point(0, 0);
      }
    } catch (e) {
      developer.log('Error Stream error: ${e.toString()}', name: 'error');
    }
  }

  /// Shows [items] in the drawer - the BottomDrawer on a phone, the
  /// SideDrawer on the web - and opens it if [open]. The trip's drawer only
  /// opens when there's something to fill in: a point of interest or great
  /// road description just added ([openPointOfInterest]), or the trip's
  /// details ([openHeader]); the drawer scrolls to it.
  void updateControllers(
      {BottomDrawerItems? items,
      bool open = false,
      int openPointOfInterest = -1,
      bool openHeader = false}) {
    try {
      if (items != null) {
        if (kIsWeb) {
          MapService().sideDrawerController!.setContent(
              content: items,
              openPointOfInterest: openPointOfInterest,
              openHeader: openHeader);
        } else {
          MapService().bottomDrawerController!.setContent(
              content: items,
              open: open,
              openPointOfInterest: openPointOfInterest,
              openHeader: openHeader);
        }
      }
      if (open) {
        if (kIsWeb) {
          MapService().sideDrawerController!.open(width: 0.4);
        } else {
          MapService().bottomDrawerController!.open();
        }
      }
    } catch (e) {
      developer.log('Error in updateControllers(): ${e.toString()}',
          name: 'error');
    }
  }

  /// Captures the map showing the whole route and keeps it in Hive as the
  /// trip's first image (caption 'map'), which publish() sends as map.png.
  /// Recaptured on every save, replacing the last, so it matches the trip.
  Future<void> _createMapImage() async {
    MapLibreMapController? controller = MapService().controller;
    CurrentTripItem trip = CurrentTripItem();
    List<List<double>> points = [for (var route in trip.routes) ...route.lines];
    if (controller == null || points.length < 2) return;
    CameraPosition? before = controller.cameraPosition;
    try {
      trip.tripActions = TripActions.saving;
      trip.highliteActions = HighliteActions.none;
      trip.tripValues.showProgress = true; // <-- hides the crosshair
      MapService().bottomDrawerController?.close();
      MapService().createTripStackController?.refresh();
      // Fit the whole route, and wait for the map's onIdle - the camera has
      // stopped and the map has drawn, so the snapshot gets the finished map
      Future<void> idle = MapService().nextIdle();
      await MapService().hidePublishedPlaces(); // only this trip's
      double west = points.map((p) => p[0]).reduce(min);
      double east = points.map((p) => p[0]).reduce(max);
      double south = points.map((p) => p[1]).reduce(min);
      double north = points.map((p) => p[1]).reduce(max);
      await controller
          .moveCamera(CameraUpdate.newLatLngBounds(
              LatLngBounds(
                  southwest: LatLng(south, west),
                  northeast: LatLng(north, east)),
              left: 40,
              top: 40,
              right: 40,
              bottom: 40))
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
      // No onIdle if the camera didn't need to move - don't wait for ever
      await idle.timeout(const Duration(seconds: 3), onTimeout: () {
        debugPrint('[_snapshot_] no onIdle after fitting the route');
      });
      // onIdle is the camera stopping: the map draws a moment later, e.g.
      // Auto-route's trip in its new colour, and tiles that have just come in
      await Future.delayed(const Duration(milliseconds: 1200));
      // Time limited - the map image is a nice-to-have and must never stop
      // the trip being saved
      Stopwatch timer = Stopwatch()..start();
      Uint8List bytes =
          await controller.takeSnapshot().timeout(const Duration(seconds: 5));
      // How the snapshot behaves on this device - it has worked, then not
      debugPrint('[_snapshot_] returned ${bytes.length} bytes in '
          '${timer.elapsedMilliseconds}ms');
      if (bytes.isNotEmpty) {
        String key = getUuid();
        await ImageRepository()
            .loadImage(key: key, uri: '$key.png', bytes: bytes);
        _setMapImage(trip, key);
        trip.mapImage = ImageInMemory(name: 'map', imageBytes: bytes);
      }
    } on TimeoutException {
      debugPrint('[_snapshot_] takeSnapshot() never returned (timed out after '
          '5s) - saving without a map image');
    } catch (e) {
      debugPrint('[_snapshot_] takeSnapshot() failed: ${e.toString()}');
    } finally {
      if (before != null) {
        await controller
            .moveCamera(CameraUpdate.newCameraPosition(before))
            .timeout(const Duration(seconds: 3), onTimeout: () => null);
      }
      MapService().showPublishedPlaces();
      // Without this the crosshair stays hidden after the save
      trip.tripValues.showProgress = false;
      trip.tripActions = TripActions.none;
      MapService().createTripStackController?.refresh();
    }
  }

  /// Makes the map the trip's first image, deleting the previous map image
  /// from Hive
  void _setMapImage(CurrentTripItem trip, String key) {
    List<Photo> photos =
        trip.images.isEmpty ? [] : photosFromJson(photoString: trip.images);
    for (Photo old in photos.where((photo) => photo.caption == 'map')) {
      ImageRepository().deleteImage(
          old.key.isNotEmpty ? old.key : getFileName(url: old.url));
    }
    photos.removeWhere((photo) => photo.caption == 'map');
    photos.insert(
        0, Photo(url: '$key.png', key: key, caption: 'map', rotation: 0));
    trip.images = '[${photos.map((photo) => photo.toString()).join(', ')}]';
  }
}
