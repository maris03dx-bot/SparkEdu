import 'package:material_ui/material_ui.dart';
import '../shared/study_materials_screen.dart';

class UploadMaterialScreen extends StatelessWidget {
  const UploadMaterialScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const StudyMaterialsScreen(teacher: true, publishOnOpen: true);
}
