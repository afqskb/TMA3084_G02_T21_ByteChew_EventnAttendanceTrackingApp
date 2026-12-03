import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

class ManageEvent extends StatelessWidget {
  const ManageEvent({super.key});
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      appBar: AppBar(title: const Text('Event Management')),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [colors.pageStart, colors.pageMid, colors.pageEnd],
          ),
        ),
      ),
    );
  }
}
