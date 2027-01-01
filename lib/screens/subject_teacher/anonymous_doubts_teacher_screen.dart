import 'package:material_ui/material_ui.dart';
import '../communication/class_communication_screen.dart';

class AnonymousDoubtsTeacherScreen extends StatelessWidget {
  const AnonymousDoubtsTeacherScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const ClassCommunicationScreen(anonymous: true);
}
