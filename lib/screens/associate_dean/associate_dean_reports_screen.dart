import 'package:material_ui/material_ui.dart';
import 'associate_dean_statistics_screen.dart';

class AssociateDeanReportsScreen extends StatelessWidget {
  const AssociateDeanReportsScreen({super.key});
  @override
  Widget build(BuildContext context) => const DeanMetricsScreen(reports: true);
}
