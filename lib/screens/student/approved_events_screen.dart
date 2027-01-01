import 'package:material_ui/material_ui.dart';
import 'event_catalogue_v2.dart';

class ApprovedEventsScreen extends StatelessWidget {
  const ApprovedEventsScreen({super.key});
  @override
  Widget build(BuildContext context) => const EventCatalogueV2(own: false);
}
