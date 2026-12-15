import 'package:event_tracking_app/screens/authenticate/authenticate.dart';
import 'package:event_tracking_app/screens/home/home.dart';
import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/models/app_user.dart';
import 'package:provider/provider.dart';

class Wrapper extends StatelessWidget {
  const Wrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<AppUser?>(context);

    if (user == null) {
      return Authenticate();
    }

    return Home(key: ValueKey(user.uid));
  }
}
