import 'package:flutter/material.dart';
import '/models/other_models.dart';
import '/theme.dart';

/// What the others on a group drive need to pick this user's car out and
/// reach them: make, model, colour, registration and mobile number. Filled in
/// from what [driver] has already (kept from the last drive), and put back
/// into [driver]. True when they tap Join, false on Cancel.
Future<bool> vehicleDetailsDialog(BuildContext context, Follower driver) async {
  final TextEditingController make =
      TextEditingController(text: driver.manufacturer);
  final TextEditingController model = TextEditingController(text: driver.model);
  final TextEditingController colour =
      TextEditingController(text: driver.carColour);
  final TextEditingController registration =
      TextEditingController(text: driver.registration);
  final TextEditingController phone =
      TextEditingController(text: driver.phoneNumber);
  Widget field(TextEditingController controller, String label,
          {TextCapitalization capitals = TextCapitalization.words,
          TextInputType type = TextInputType.name,
          bool last = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          textCapitalization: capitals,
          keyboardType: type,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          style: formTextStyle,
          decoration: formDecoration(label),
        ),
      );
  bool join = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Your car for this drive'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text("So the others can pick you out on the road "
                        'and reach you.'),
                  ),
                  field(make, 'Make'),
                  field(model, 'Model'),
                  field(colour, 'Colour'),
                  field(registration, 'Registration',
                      capitals: TextCapitalization.characters),
                  field(phone, 'Mobile number',
                      capitals: TextCapitalization.none,
                      type: TextInputType.phone,
                      last: true),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Join')),
          ],
        ),
      ) ??
      false;
  if (join) {
    driver.manufacturer = make.text.trim();
    driver.model = model.text.trim();
    driver.carColour = colour.text.trim();
    driver.registration = registration.text.trim().toUpperCase();
    driver.phoneNumber = phone.text.trim();
  }
  for (TextEditingController c in [make, model, colour, registration, phone]) {
    c.dispose();
  }
  return join;
}
