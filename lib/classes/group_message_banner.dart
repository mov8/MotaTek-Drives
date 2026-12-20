import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/services/group_drive_service.dart';
import '/theme.dart';

/// A group drive message that has just arrived, under the directions while
/// following: who, and what they said, in words big enough to take in at a
/// glance. It goes by itself, or at a tap on its cross.
class GroupMessageBanner extends StatelessWidget {
  const GroupMessageBanner({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TripMessage?>(
        valueListenable: GroupDriveService().arrived,
        builder: (context, message, _) => message == null
            ? const SizedBox.shrink()
            : Material(
                color: Colors.white,
                elevation: 4,
                child: ListTile(
                  leading: Icon(Icons.chat_bubble,
                      color: DrivesColours.current.brand, size: 30),
                  title: Text('${message.sender}: ${message.message}',
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.black)),
                  trailing: IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close, color: Colors.black54),
                    onPressed: GroupDriveService().dismissMessage,
                  ),
                ),
              ),
      );
}
