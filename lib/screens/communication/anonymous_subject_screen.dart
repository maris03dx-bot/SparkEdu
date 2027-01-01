import 'package:material_ui/material_ui.dart';
import 'class_communication_screen.dart';

class AnonymousSubjectScreen extends StatelessWidget {
  const AnonymousSubjectScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const ClassCommunicationScreen(anonymous: true);
}
