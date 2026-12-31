import 'package:material_ui/material_ui.dart';
import 'class_communication_screen.dart';

class GroupChatScreen extends StatelessWidget {
  const GroupChatScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const ClassCommunicationScreen(anonymous: false);
}
