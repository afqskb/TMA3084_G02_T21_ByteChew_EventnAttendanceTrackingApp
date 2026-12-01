import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:event_tracking_app/services/auth.dart';
import 'package:event_tracking_app/shared/app_themes.dart';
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

  Widget _buildDrawerItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool active = false,
    bool outlined = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: active
                ? LinearGradient(
                    colors: [colors.accentStart, colors.accentEnd],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            border: outlined ? Border.all(color: colors.accentEnd) : null,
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
                    color: active ? colors.onAccent : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: active ? colors.onAccent : scheme.onSurface,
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
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    return Drawer(
      width: 320,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.horizontal(
          right: Radius.circular(28),
        ),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.drawerStart, colors.drawerMid, colors.drawerEnd],
            stops: const [0, .45, 1],
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.bottomLeft,
              radius: 1.15,
              colors: [
                colors.accentEnd.withValues(alpha: .35),
                colors.accentEnd.withValues(alpha: 0),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(28, 48, 18, 24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colors.accentEnd.withValues(alpha: .25),
                        colors.accentEnd.withValues(alpha: 0),
                      ],
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ByteChew',
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 30,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Campus events, found for you',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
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
                          color: colors.panelAlt,
                          border: Border.all(color: colors.accentEnd),
                        ),
                        child: IconButton(
                          tooltip: 'Close menu',
                          padding: EdgeInsets.zero,
                          icon: Icon(Icons.close, color: scheme.onSurface),
                          onPressed: () => Navigator.pop(homeContext),
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 38),
                  child: Column(
                    children: [
                      Divider(color: colors.border, height: 1),
                      const SizedBox(height: 16),
                      Material(
                        color: Colors.transparent,
                        child: Ink(
                          height: 72,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(36),
                            border: Border.all(color: colors.border),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [colors.panel, colors.panelAlt],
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
                                      color: colors.panelAlt,
                                      border: Border.all(
                                        color: colors.accentStart,
                                        width: 2,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.person_outline,
                                      color: scheme.onSurface,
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
                                          style: TextStyle(
                                            color: scheme.onSurface,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          'View profile',
                                          style: TextStyle(
                                            color: scheme.onSurfaceVariant,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Divider(height: 1, color: colors.border),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 25, 24, 8),
                    children: [
                      _buildDrawerItem(
                        context,
                        icon: Icons.home_outlined,
                        title: 'Home',
                        active: true,
                        onTap: () => Navigator.pop(homeContext),
                      ),
                      _buildDrawerItem(
                        context,
                        icon: Icons.event_available_outlined,
                        title: 'Booked Events',
                        onTap: () => _openDrawerPage(const EventJoined()),
                      ),
                      _buildDrawerItem(
                        context,
                        icon: Icons.location_on_outlined,
                        title: 'Campus Map',
                        onTap: () =>
                            _openDrawerPage(CampusMap(userRole: userRole)),
                      ),
                      _buildDrawerItem(
                        context,
                        icon: Icons.settings_outlined,
                        title: 'Settings',
                        onTap: () => _openDrawerPage(const UserSettings()),
                      ),
                      if (_canManageEvents) ...[
                        Divider(color: colors.border),
                        Text(
                          'EVENT MANAGEMENT',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        _buildDrawerItem(
                          context,
                          icon: Icons.add_circle_outline,
                          title: 'Create Event',
                          onTap: () => _showPlaceholder('Create Event'),
                        ),
                        _buildDrawerItem(
                          context,
                          icon: Icons.event_note_outlined,
                          title: 'Manage My Events',
                          onTap: () => _showPlaceholder('Manage My Events'),
                        ),
                      ],
                      if (_isAdmin) ...[
                        Divider(color: colors.border),
                        Text(
                          'ADMINISTRATION',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        _buildDrawerItem(
                          context,
                          icon: Icons.fact_check_outlined,
                          title: 'Review Event Submissions',
                          onTap: () =>
                              _showPlaceholder('Review Event Submissions'),
                        ),
                        _buildDrawerItem(
                          context,
                          icon: Icons.admin_panel_settings_outlined,
                          title: 'User Management',
                          onTap: () => _showPlaceholder('User Management'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _buildDrawerItem(
                    context,
                    icon: Icons.logout,
                    title: 'Log out',
                    outlined: true,
                    onTap: () async {
                      Navigator.pop(homeContext);
                      await auth.signOut();
                    },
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