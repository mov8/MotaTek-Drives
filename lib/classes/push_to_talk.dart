import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:universal_io/io.dart' show File;
import '/classes/group_message_menu.dart';
import '/classes/in_app_notice.dart';
import '/helpers/create_trip_helpers.dart' show getUuid;
import '/helpers/log.dart' as developer;
import '/services/group_drive_service.dart';
import '/theme.dart';

/// Walkie-talkie on a group drive: hold it down and talk, let go to send -
/// to everyone, or with [to] (an email) to one driver. A clip is at most
/// [_longest], recorded as 16kHz mono WAV, which every platform can play.
class PushToTalk extends StatefulWidget {
  final String to;
  /// A full width button with its name on it, for the Group drawer's first
  /// tile - else a round one
  final bool wide;

  const PushToTalk({super.key, this.to = '', this.wide = false});

  @override
  State<PushToTalk> createState() => _PushToTalkState();
}

class _PushToTalkState extends State<PushToTalk> {
  static const Duration _longest = Duration(seconds: 30);
  // let go sooner than this and it was a tap, not something said
  static const Duration _shortest = Duration(milliseconds: 600);

  AudioRecorder? _recorder;
  Timer? _limit;
  DateTime _started = DateTime.now();
  bool _held = false;
  bool _recording = false;

  @override
  void dispose() {
    _limit?.cancel();
    _recorder?.dispose();
    super.dispose();
  }

  Future<void> _press() async {
    if (_held || _recording) return;
    setState(() => _held = true);
    try {
      _recorder ??= AudioRecorder();
      if (!await _recorder!.hasPermission()) {
        InAppNotice.show('Drives needs the microphone for that');
        return _let();
      }
      // (let go while the microphone was being allowed)
      if (!_held || !mounted) return;
      String path = '';
      if (!kIsWeb) {
        path = '${(await getTemporaryDirectory()).path}/${getUuid()}.wav';
      }
      await _recorder!.start(
          const RecordConfig(
              encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
          path: path);
      _started = DateTime.now();
      _recording = true;
      _limit = Timer(_longest, _release);
      if (!_held) await _release();
    } catch (e) {
      developer.log('PushToTalk: ${e.toString()}', name: 'error');
      InAppNotice.show("The microphone couldn't be used");
      _let();
    }
  }

  void _let() {
    if (mounted) setState(() => _held = false);
  }

  /// Stops recording and sends what was said
  Future<void> _release() async {
    _let();
    if (!_recording) return;
    _recording = false;
    _limit?.cancel();
    try {
      final bool said = DateTime.now().difference(_started) >= _shortest;
      final String? path = await _recorder?.stop();
      if (path == null || path.isEmpty) return;
      Uint8List bytes;
      if (kIsWeb) {
        bytes = (await http.get(Uri.parse(path))).bodyBytes; // a blob: url
      } else {
        File file = File(path);
        bytes = await file.readAsBytes();
        await file.delete();
      }
      if (!said) {
        InAppNotice.show('Hold the button down while you talk');
      } else if (bytes.isNotEmpty) {
        GroupDriveService().sendVoice(bytes, to: widget.to);
      }
    } catch (e) {
      developer.log('PushToTalk: ${e.toString()}', name: 'error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colours = Theme.of(context).colorScheme;
    final bool everyone = widget.to.isEmpty;
    final String said =
        'Hold to talk to ${everyone ? 'everyone' : 'this driver'}';
    final Widget talk = Semantics(
      button: true,
      label: said,
      // a long press here is talking - not the tile's, which moves the map
      child: GestureDetector(
        onTap: () {},
        onLongPress: () {},
        child: Listener(
          onPointerDown: (_) => _press(),
          onPointerUp: (_) => _release(),
          onPointerCancel: (_) => _release(),
          child: Material(
            color: _held ? colours.error : colours.primary,
            shape: widget.wide ? const StadiumBorder() : const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisSize:
                    widget.wide ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.mic,
                      color: _held ? colours.onError : colours.onPrimary),
                  if (widget.wide) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(_held ? 'Talking' : 'Everyone',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color:
                                  _held ? colours.onError : colours.onPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!everyone) return talk;
    // a hint under the mouse - never on a long press, which is talking
    return Tooltip(
        message: said, triggerMode: TooltipTriggerMode.manual, child: talk);
  }
}

/// The Group drawer's first tile: the ready-made messages and the
/// walkie-talkie to everyone, across its width, and a switch to stop hearing
/// what's said
class GroupControls extends StatelessWidget {
  const GroupControls({super.key});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
          child: Row(children: [
            const Expanded(child: GroupMessageMenu()),
            const SizedBox(width: 8),
            const Expanded(child: PushToTalk(wide: true)),
            ValueListenableBuilder<bool>(
              valueListenable: GroupDriveService().muted,
              builder: (context, muted, _) => IconButton(
                tooltip: muted ? 'Voice is muted' : 'Mute voice',
                icon: Icon(muted ? Icons.volume_off : Icons.volume_up,
                    color: DrivesColours.current.ink),
                onPressed: () => GroupDriveService().muted.value = !muted,
              ),
            ),
          ]),
        ),
      );
}
