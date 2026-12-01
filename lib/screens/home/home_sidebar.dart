import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:event_tracking_app/services/auth.dart';
import 'package:event_tracking_app/screens/settings/settings.dart';
import 'package:event_tracking_app/screens/profile/profile.dart';
import 'package:event_tracking_app/screens/event_booked/event_booked.dart';

import '../campus_map/campus_map.dart';

class HomeSidebar extends StatelessWidget {
  const HomeSidebar({
    super.key,
    required this.userRole,
    required this.auth,
    required this.homeContext,
  });

  final String userRole;
  final AuthService auth;
  final BuildContext homeContext;

  bool get _canManageEvents => userRole == 'organizer' || userRole == 'admin';
  bool get _isAdmin => userRole == 'admin';

  void _showPlaceholder(String feature) {
    Navigator.pop(homeContext);

    ScaffoldMessenger.of(homeContext).showSnackBar(
      SnackBar(content: Text('$feature will be implemented later.')),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool active = false,
    bool outlined = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: active
                ? const LinearGradient(
                    colors: [Color(0xff6a8dff), Color(0xff2a55e8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            border: outlined
                ? Border.all(color: const Color(0xff3b63f0))
                : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 24,
                    color: active ? Colors.white : const Color(0xffbcd0ff),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: active ? Colors.white : const Color(0xffd5dbf0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openDrawerPage(Widget page) {
    Navigator.pop(homeContext);
    Navigator.push(homeContext, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Drawer(
      width: 320,
      backgroundColor: const Color(0xff04060f),
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
        side: BorderSide(color: Color(0xff304d9e)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff0a1026), Color(0xff04060f), Color(0xff02030a)],
            stops: [0, .45, 1],
          ),
        ),
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.bottomLeft,
              radius: 1.15,
              colors: [Color(0x592a55e8), Color(0x002a55e8)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(28, 48, 18, 24),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x731b3fbf), Color(0x001b3fbf)],
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ByteChew',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Campus events, found for you',
                              style: TextStyle(
                                color: Color(0xff9fb2ea),
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xff0b1a40),
                          border: Border.all(color: const Color(0xff2a55e8)),
                        ),
                        child: IconButton(
                          tooltip: 'Close menu',
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(homeContext),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 28),
                  child: Divider(height: 1, color: Color(0xff2a3f8f)),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 25, 24, 8),
                    children: [
                      _buildDrawerItem(
                        icon: Icons.home_outlined,
                        title: 'Home',
                        active: true,
                        onTap: () => Navigator.pop(homeContext),
                      ),
                      _buildDrawerItem(
                        icon: Icons.event_available_outlined,
                        title: 'Booked Events',
                        onTap: () => _openDrawerPage(const EventJoined()),
                      ),
                      _buildDrawerItem(
                        icon: Icons.location_on_outlined,
                        title: 'Campus Map',
                        onTap: () =>
                            _openDrawerPage(CampusMap(userRole: userRole)),
                      ),
                      _buildDrawerItem(
                        icon: Icons.settings_outlined,
                        title: 'Settings',
                        onTap: () => _openDrawerPage(const UserSettings()),
                      ),
                      if (_canManageEvents) ...[
                        const Divider(color: Color(0xff2a3f8f)),
                        const Text(
                          'EVENT MANAGEMENT',
                          style: TextStyle(
                            color: Color(0xff9fb2ea),
                            fontSize: 12,
                          ),
                        ),
                        _buildDrawerItem(
                          icon: Icons.add_circle_outline,
                          title: 'Create Event',
                          onTap: () => _showPlaceholder('Create Event'),
                        ),
                        _buildDrawerItem(
                          icon: Icons.event_note_outlined,
                          title: 'Manage My Events',
                          onTap: () => _showPlaceholder('Manage My Events'),
                        ),
                      ],
                      if (_isAdmin) ...[
                        const Divider(color: Color(0xff2a3f8f)),
                        const Text(
                          'ADMINISTRATION',
                          style: TextStyle(
                            color: Color(0xff9fb2ea),
                            fontSize: 12,
                          ),
                        ),
                        _buildDrawerItem(
                          icon: Icons.fact_check_outlined,
                          title: 'Review Event Submissions',
                          onTap: () =>
                              _showPlaceholder('Review Event Submissions'),
                        ),
                        _buildDrawerItem(
                          icon: Icons.admin_panel_settings_outlined,
                          title: 'User Management',
                          onTap: () => _showPlaceholder('User Management'),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 38),
                  child: Column(
                    children: [
                      const Divider(color: Color(0xff2a3f8f), height: 1),
                      const SizedBox(height: 16),
                      Material(
                        color: Colors.transparent,
                        child: Ink(
                          height: 72,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(36),
                            border: Border.all(color: const Color(0xff2a3f8f)),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xff07102a), Color(0xff0f1f55)],
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(36),
                            onTap: () => _openDrawerPage(const Profile()),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xff0b1a40),
                                      border: Border.all(
                                        color: const Color(0xff5b8cff),
                                        width: 2,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.person_outline,
                                      color: Colors.white,
                                      size: 34,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          user?.displayName ??
                                              user?.email?.split('@').first ??
                                              'Name',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const Text(
                                          'View profile',
                                          style: TextStyle(
                                            color: Color(0xff8fa6e8),
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: Color(0xff8fa6e8),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildDrawerItem(
                        icon: Icons.logout,
                        title: 'Log out',
                        outlined: true,
                        onTap: () async {
                          Navigator.pop(homeContext);
                          await auth.signOut();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
