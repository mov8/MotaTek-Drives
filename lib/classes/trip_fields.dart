import 'package:flutter/material.dart';
import '/classes/classes.dart';
import '/helpers/edit_helpers.dart';
import '/services/services.dart';
import '/theme.dart';

/// The trip's name, summary and details, typed straight into the trip - in
/// its heading (TripHeaderTile) and at the top of what Auto-route suggests
/// (PlannerPanel). The details scroll once they're long. With [canWrite],
/// Write it for me writes all three from the trip's route and points of
/// interest - not for Auto-route, which has written its own.
class TripFields extends StatefulWidget {
  final bool canWrite;

  /// Something was typed or written, e.g. for the heading's title to follow
  final VoidCallback? onChanged;

  /// White boxes, for a white tile - not in Auto-route, whose other boxes
  /// take the panel's colour
  final bool white;

  const TripFields(
      {super.key, this.canWrite = true, this.onChanged, this.white = true});

  @override
  State<TripFields> createState() => _TripFieldsState();
}

class _TripFieldsState extends State<TripFields> {
  CurrentTripItem get _trip => CurrentTripItem();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _summary = TextEditingController();
  final TextEditingController _details = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _writing = false;
  String _problem = '';

  @override
  void initState() {
    super.initState();
    if (widget.canWrite) PlannerService().checkAllowance();
  }

  @override
  void didUpdateWidget(TripFields old) {
    super.didUpdateWidget(old);
    if (widget.canWrite && !old.canWrite) PlannerService().checkAllowance();
  }

  @override
  void dispose() {
    for (TextEditingController c in [_title, _summary, _details]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  /// The trip's words may be changed elsewhere - another route planned, a
  /// stop swapped - so the fields follow them
  void _follow() {
    for (var (field, words) in [
      (_title, _trip.title),
      (_summary, _trip.subTitle),
      (_details, _trip.body),
    ]) {
      if (field.text != words) field.text = words;
    }
  }

  InputDecoration _field(String label, String hint) => InputDecoration(
      filled: widget.white,
      fillColor: Colors.white,
      border: const OutlineInputBorder(),
      alignLabelWithHint: true,
      labelText: label,
      hintText: hint);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: PlannerService(),
      builder: (context, _) {
        // here, not in build(): this is what runs when Auto-route changes them
        _follow();
        PlannerService planner = PlannerService();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6), // room for the first label
            TextField(
              key: const Key('tripName'),
              controller: _title,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TitleCaseFormatter()],
              decoration: _field('Trip name', 'Give your trip a name...'),
              onChanged: (text) => _changed(() => _trip.title = text),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('tripSummary'),
              controller: _summary,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [SentenceCaseFormatter()],
              decoration:
                  _field('Trip summary', 'A short summary of your trip...'),
              onChanged: (text) => _changed(() => _trip.subTitle = text),
            ),
            const SizedBox(height: 10),
            Scrollbar(
              controller: _scroll,
              child: TextField(
                key: const Key('tripDetails'),
                controller: _details,
                scrollController: _scroll,
                minLines: 4,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [SentenceCaseFormatter()],
                decoration: _field('Trip details', 'Describe your trip...'),
                onChanged: (text) => _changed(() => _trip.body = text),
              ),
            ),
            if (widget.canWrite) ...[
              const SizedBox(height: 8),
              if (!planner.canDescribe)
                _noneLeft(context, planner.describeAllowance!),
              Align(
                alignment: Alignment.centerLeft,
                // AI's own colours
                child: Theme(
                  data: aiTheme(Theme.of(context)),
                  child: OutlinedButton.icon(
                    icon: _writing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome),
                    label: Text(_writing ? 'Writing...' : 'Write it for me'),
                    onPressed: _writing || !planner.canDescribe
                        ? null
                        : _writeItForMe,
                  ),
                ),
              ),
            ],
            if (_problem.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_problem,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        );
      },
    );
  }

  /// A change to the trip's words - it needs saving again
  void _changed(VoidCallback change) {
    change();
    if (_trip.isSaved) {
      _trip.isSaved = false;
      MapService().createTripStackController?.refresh();
    }
    if (_problem.isNotEmpty) setState(() => _problem = '');
    if (PlannerService().saveProblem.isNotEmpty) PlannerService().clearRefusal();
    widget.onChanged?.call();
  }

  /// Before they try: Write it for me has been used all it can for now
  Widget _noneLeft(BuildContext context, Map allowance) {
    DateTime? next = DateTime.tryParse(allowance['next'] ?? '');
    String when = next == null
        ? 'later'
        : '${next.day == DateTime.now().day ? 'at' : 'tomorrow at'} '
            '${next.hour.toString().padLeft(2, '0')}:'
            '${next.minute.toString().padLeft(2, '0')}';
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text("Write it for me has written all ${allowance['limit']} "
            'descriptions it can for you in 24 hours - it can write another '
            '$when. You can still write your own.'),
      ),
    );
  }

  /// Write it for me - the name, summary and details from the trip as it
  /// is now: its route (the towns and roads) and its points of interest, as
  /// the user described them
  Future<void> _writeItForMe() async {
    bool written = _trip.title.isNotEmpty ||
        _trip.subTitle.isNotEmpty ||
        _trip.body.isNotEmpty;
    if (written && !await _replaceConfirmed()) return;
    if (!mounted) return;
    setState(() => _writing = true);
    var (fields, problem) = await describeTrip(_trip);
    PlannerService().checkAllowance();
    if (!mounted) return;
    setState(() => _writing = false);
    if (fields == null) return setState(() => _problem = problem ?? '');
    _changed(() {
      _trip.title = fields['title'] ?? _trip.title;
      _trip.subTitle = fields['summary'] ?? _trip.subTitle;
      _trip.body = fields['description'] ?? _trip.body;
    });
    setState(() {});
  }

  Future<bool> _replaceConfirmed() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace the trip details?'),
          content: const Text(
              'Drives will write a new name, summary and details from the '
              "trip as it is now. What's there now will be replaced."),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Write it')),
          ],
        ),
      ) ??
      false;
}
