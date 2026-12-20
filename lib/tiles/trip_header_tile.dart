import 'package:flutter/material.dart';
import '/classes/classes.dart'; //   my_trip_item.dart';
import '/helpers/edit_helpers.dart';
import '/constants.dart';
import '/helpers/log.dart' as developer;
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;
import '/services/services.dart';

class TripHeaderController {
  _TripHeaderTileState? _tripHeaderTileState;

  void _addState(_TripHeaderTileState tripHeaderTileState) {
    _tripHeaderTileState = tripHeaderTileState;
  }

  bool get isAttached => _tripHeaderTileState != null;

  void edit() {}

  void refresh() {
    try {
      _tripHeaderTileState?.refresh();
    } catch (e) {
      developer.log(
          'Error TripHeaderController().refresh() error: ${e.toString()}',
          name: 'error');
    }
  }

  void clear() {
    try {
      _tripHeaderTileState?.clear();
    } catch (e) {
      developer.log(
          'Error TripHeaderController().refresh() error: ${e.toString()}',
          name: 'error');
    }
  }

  void collapse() {
    try {
      _tripHeaderTileState?.collapse();
    } catch (e) {
      developer.log('Error TripHeaderTile().collapse() error: ${e.toString()}',
          name: 'error');
    }
  }

  void dismissKeyboard() {
    try {
      _tripHeaderTileState?.dismissKeyboard();
    } catch (e) {
      developer.log(
          'Error TripHeaderTile().dismissKeyboard() error: ${e.toString()}',
          name: 'error');
    }
  }

  void expand() {
    try {
      _tripHeaderTileState?.expand();
    } catch (e) {
      developer.log('Error TripHeaderTile().collapse() error: ${e.toString()}',
          name: 'error');
    }
  }
}

class TripHeaderTile extends StatefulWidget {
  final CurrentTripItem tripItem;
  final TripHeaderController? controller;
  final Function(bool) onUpdate;
  final int index;
  final AppState appState;
  bool expanded;

  TripHeaderTile({
    super.key,
    this.controller,
    required this.index,
    required this.tripItem,
    required this.appState,
    required this.onUpdate,
    this.expanded = false,
  });

  @override
  State<TripHeaderTile> createState() => _TripHeaderTileState();
}

/// The trip being planned or followed: its name, summary and details - typed
/// here while it can be changed, as Create manually opens it and as Save trip
/// does for one that lacks them. A saved trip's are only read, until Edit
/// route.
class _TripHeaderTileState extends State<TripHeaderTile> {
  final ExpansibleController _expandController = ExpansibleController();

  /// The trip whose heading the user has open - the drawer's tiles are made
  /// again by what's done on the map, and it stays open
  static String _openFor = '';

  @override
  void initState() {
    super.initState();
    widget.controller?._addState(this);
    // Opened for them, e.g. by Create manually - it stays open too
    if (widget.expanded) _openFor = CurrentTripItem().uri;
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void refresh() => setState(() {});

  void clear() => setState(() {});

  void collapse() => _expandController.collapse();

  void expand() => _expandController.expand();

  void dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _showStart() {
    var routes = widget.tripItem.routes;
    if (routes.isNotEmpty && routes.first.lines.isNotEmpty) {
      List start = routes.first.lines.first;
      MapService().showInView(LatLng(start[1].toDouble(), start[0].toDouble()));
    }
  }

  /// While a save waits for the details: how to finish it - the map's Save
  /// trip chip, or where the drawer covers that, a button here
  Widget _waiting(CurrentTripItem trip) => ListenableBuilder(
        listenable: PlannerService(),
        builder: (context, _) {
          PlannerService planner = PlannerService();
          VoidCallback? save = planner.saving;
          if (save == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (chipsBesideDrawer)
                  Text('To save, tap Save trip on the map.',
                      style: Theme.of(context).textTheme.titleSmall)
                else
                  FilledButton.icon(
                    icon: const Icon(Icons.save),
                    label: const Text('Save trip'),
                    onPressed: () {
                      if (trip.headerComplete() != 7) {
                        return planner.refuseSave();
                      }
                      dismissKeyboard();
                      save();
                    },
                  ),
                if (planner.saveProblem.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(planner.saveProblem,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
              ],
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    CurrentTripItem trip = CurrentTripItem();
    TextStyle? small = Theme.of(context).textTheme.bodyMedium;
    bool editable = widget.appState != AppState.driveTrip && !trip.readOnly;
    return RrExpansionTile(
        context: context,
        child: ExpansionTile(
          leading: const Icon(Icons.directions_car_filled_outlined,
              size: 30, color: Colors.black),
          collapsedBackgroundColor: Colors.white,
          controller: _expandController,
          backgroundColor: Colors.white,
          title: Text(trip.title.isEmpty ? 'Trip details' : trip.title,
              style: titleStyle(context: context, color: Colors.black)),
          subtitle: trip.miles == 0 && trip.subTitle.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (trip.miles > 0)
                      Text('${trip.miles.toStringAsFixed(1)} miles'),
                    if (trip.subTitle.isNotEmpty)
                      Text(trip.subTitle,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
          initiallyExpanded: widget.expanded ||
              (trip.uri.isNotEmpty && _openFor == trip.uri),
          // Shows the start of the trip being planned
          onExpansionChanged: (expanded) {
            _openFor = expanded ? trip.uri : '';
            if (expanded) _showStart();
          },
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          children: [
            if (editable) ...[
              TripFields(
                // Auto-route has written its own trip's - and until there's a
                // route there's nothing to write about
                canWrite: !trip.aiSuggestion &&
                    trip.routes.any((r) => r.lines.length > 1),
                onChanged: () => setState(() {}),
              ),
              _waiting(trip),
            ] else if (trip.body.isNotEmpty)
              Text(trip.body, style: small),
          ],
        ));
  }
}
