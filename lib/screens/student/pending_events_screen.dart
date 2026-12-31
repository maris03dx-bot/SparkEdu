import 'package:material_ui/material_ui.dart';
import 'event_catalogue_v2.dart';

class PendingEventsScreen extends StatelessWidget {
  const PendingEventsScreen({super.key});
  @override
  Widget build(BuildContext context) => const EventCatalogueV2(own: true);
}
