// import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
//import 'package:firebase_auth/firebase_auth.dart';

import 'package:event_tracking_app/screens/settings/manage_email/manage_email.dart';
import 'package:event_tracking_app/screens/settings/link_account/link_account.dart';
import 'package:event_tracking_app/screens/settings/manage_credential/manage_credential.dart';
import 'package:event_tracking_app/screens/settings/view_permission/view_permission.dart';
import 'package:event_tracking_app/screens/settings/notification_preference/notification_preference.dart';
import 'package:event_tracking_app/services/theme_service.dart';

class UserSettings extends StatelessWidget {
  const UserSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final themeService = context.watch<ThemeService>();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          // Preferences
          _SectionTitle(
            title: 'Preferences',
            subtitle: 'Personalise your app experience',
          ),
          const SizedBox(height: 12),
          // APPEARANCE: Light, Dark, or System default.
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.palette_outlined),
                    title: Text(
                      'Appearance',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('Choose how the app looks'),
                  ),
                  const SizedBox(height: 12),

                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                        icon: Icon(Icons.settings_suggest_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: {themeService.themeMode},
                    onSelectionChanged: (selection) {
                      themeService.setThemeMode(selection.first);
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),

          // Account
          _SectionTitle(
            title: 'Account',
            subtitle: 'Manage your account information',
          ),
          const SizedBox(height: 12),

          _SettingsGroup(
            children: [
              _SettingsTile(
                icon: Icons.email_outlined,
                title: 'Email Address',
                subtitle: 'Manage your sign-in email',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ManageEmail(),
                    ),
                  );
                },
              ),
              _SettingsDivider(),
              _SettingsTile(
                icon: Icons.link_outlined,
                title: 'Linked Accounts',
                subtitle: 'Manage connected sign-in providers',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const LinkAccount(),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Security & Permissions
          _SectionTitle(
            title: 'Security & Permissions',
            subtitle: 'Manage your account security and access',
          ),
          const SizedBox(height: 12),

          _SettingsGroup(
            children: [
              _SettingsTile(
                icon: Icons.lock_outline,
                title: 'Password & Sign-in',
                subtitle: 'Manage password and authentication methods',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ManageCredential(),
                    ),
                  );
                },
              ),
              _SettingsDivider(),
              _SettingsTile(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Permissions',
                subtitle: 'View your account access and role',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ViewPermission(),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Notifications
          _SectionTitle(
            title: 'Notifications',
            subtitle: 'Control the updates you receive',
          ),
          const SizedBox(height: 12),

          _SettingsGroup(
            children: [
              _SettingsTile(
                icon: Icons.notifications_outlined,
                title: 'Notification Preferences',
                subtitle: 'Manage reminders and event updates',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const NotificationPreference(),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Danger Zone
          _SectionTitle(
            title: 'Danger Zone',
            subtitle: 'Manage permanent account actions',
            color: colors.error,
          ),
          const SizedBox(height: 12),

          _SettingsGroup(
            children: [
              _SettingsTile(
                icon: Icons.delete_forever_outlined,
                title: 'Delete Account',
                subtitle: 'Permanently delete your account',
                iconColor: colors.error,
                titleColor: colors.error,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Account deletion is not available in this version.',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 36),

          // Footer
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.event_available_outlined,
                  size: 30,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(height: 8),
                Text(
                  'UNIMAS Events',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'More settings and features can be added here.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Section heading
class _SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Color? color;

  const _SectionTitle({required this.title, this.subtitle, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color ?? colors.onSurface,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 3),
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

// Rounded settings card group
class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;

  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(children: children),
    );
  }
}

// Settings divider
class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Divider(
      height: 1,
      thickness: 0.7,
      indent: 68,
      endIndent: 16,
      color: colors.outlineVariant.withValues(alpha: 0.5),
    );
  }
}

// Individual settings tile
class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? titleColor;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      minLeadingWidth: 0,
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: (iconColor ?? colors.primary).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: iconColor ?? colors.primary, size: 21),
      ),
      title: Text(
        title,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: titleColor ?? colors.onSurface,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: colors.onSurfaceVariant,
        size: 22,
      ),
      onTap: onTap,
    );
  }
}
