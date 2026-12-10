# ByteChew – Event & Attendance Tracking App

**TMA3084 | Group 02 | Team 21 | Universiti Malaysia Sarawak (UNIMAS)**

## Overview

ByteChew is a Flutter-based event and attendance tracking application designed to simplify event discovery, registration and management for the UNIMAS community and the general public. It provides a central platform for discovering events, confirming attendance, locating venues and managing event submissions through role-based access.

## Objectives

- Centralise university event information and improve event accessibility.
- Simplify attendance registration and cancellation.
- Support organisers in managing events and administrators in reviewing submissions and managing accounts.
- Reduce reliance on printed posters and paper-based attendance registration.

## Features

- **Authentication and profiles:** Account registration, sign-in, password recovery and role-based profile management.
- **Event discovery:** Browse published events according to account permissions, with event details, dates, venues, fees and posters.
- **AI-assisted search:** Search for relevant events using natural-language queries through Firebase AI.
- **Attendance registration:** Confirm or cancel attendance, view booked events and update attendee counts through Firestore transactions.
- **Campus map:** View event locations using OpenStreetMap and open external map directions.
- **Event management:** Organisers can create and manage event submissions, including event information and posters.
- **Admin dashboard:** Review event submissions, remove published events and navigate directly to user management.
- **User management:** Search accounts by name, matric number or email, filter by role and manage permitted role changes.
- **Appearance:** Light, dark and system theme options.

## User Roles

| Role | Main permissions |
| --- | --- |
| Public | Browse and register for published public events; manage personal profile. |
| Student | Browse and register for eligible public and university events; manage student profile. |
| Staff | Browse and register for eligible public and university events; manage staff profile. |
| Organizer | Manage own event submissions and access eligible events. |
| Admin | Review event submissions, remove events and manage user accounts and permitted role changes. |

Access is subject to the deployed Firestore security rules, event visibility, registration status and capacity. The application uses `organizer` as the stored role value.

## Technology Stack

| Technology | Purpose |
| --- | --- |
| Flutter and Dart | Application development |
| Material UI | User interface components |
| Firebase Authentication | Authentication and account management |
| Cloud Firestore | User, event and attendance data |
| Firebase Storage | Image storage |
| Firebase AI | AI-assisted event search |
| Provider | State management |
| Shared Preferences | Local preferences and theme settings |
| flutter_map and OpenStreetMap | Campus map and event markers |
| GitHub Actions | Automated static analysis and tests |

## Getting Started

### Prerequisites

- Flutter SDK (use the team-agreed version; currently the target is Flutter 3.50.1)
- Compatible Dart SDK (`^3.13.4` in the supplied `pubspec.yaml`)
- Git
- VS Code or Android Studio
- Android SDK and an emulator or physical device for Android development
- Access to the team's Firebase project or an authorised development Firebase project

Check your environment:

```bash
flutter --version
flutter doctor
```

For Android, resolve any SDK issues and accept licenses if required:

```bash
flutter doctor --android-licenses
```

### 1. Clone the repository

```bash
git clone https://github.com/afqskb/TMA3084_G02_T21_ByteChew_EventnAttendanceTrackingApp.git
cd TMA3084_G02_T21_ByteChew_EventnAttendanceTrackingApp
```

### 2. Install dependencies

```bash
flutter pub get
```

### 3. Configure Firebase

The repository excludes local Firebase configuration files. Obtain the approved configuration from the project maintainer or configure an authorised Firebase development project.

To generate FlutterFire configuration, install the Firebase CLI using the [official instructions](https://firebase.google.com/docs/cli), then run:

```bash
firebase login
dart pub global activate flutterfire_cli
flutterfire configure
```

Select the authorised Firebase project and intended platforms. Ensure `lib/firebase_options.dart` is generated. Depending on the platform and authentication providers, additional native configuration may be required.

Configure the Firebase services used by the application:

- Firebase Authentication and the required sign-in providers.
- Cloud Firestore, approved security rules and required query indexes.
- Firebase Storage and its access rules for image uploads.
- Firebase AI and any required App Check configuration.

Coordinate changes to shared Firebase settings with the team. Do not use permissive production security rules. Firebase services may have billing or quota requirements; verify these before enabling services.

The following files are excluded by the project's `.gitignore` and should remain local under the team's repository policy:

```text
lib/firebase_options.dart
android/app/google-services.json
ios/Runner/GoogleService-Info.plist
android/app/src/main/res/raw/msal_config.json
firebase.json
```

Never commit private credentials, service account keys or signing keys.

### 4. Run the application

Start an emulator or connect a device, then run:

```bash
flutter devices
flutter run
```

For a specific configured device:

```bash
flutter run -d <device-id>
```

## Project Structure

```text
lib/
├── data/                 # Event data helpers
├── models/               # Application data models
├── screens/
│   ├── admin/             # Event review and user management
│   ├── authenticate/      # Sign-in, registration and password recovery
│   ├── campus_map/        # Campus map
│   ├── event_booked/      # Booked events
│   ├── event_details/     # Event information and attendance
│   ├── home/              # Event discovery and navigation
│   ├── notifications/     # Notification screen
│   ├── organiser/         # Event creation and management
│   ├── profile/           # User profiles
│   ├── settings/          # Application and account settings
│   └── wrapper.dart       # Authentication-based navigation
├── services/
│   ├── ai_search.dart     # AI-assisted search
│   ├── attendance.dart    # Event queries and attendance transactions
│   ├── auth.dart          # Authentication service
│   ├── database.dart      # Database operations
│   ├── event_expiry.dart  # Event expiry handling
│   └── theme_service.dart # Theme preferences
├── shared/                # Shared UI, themes and utilities
├── firebase_options.dart  # Generated local Firebase configuration
└── main.dart              # Application entry point

test/                      # Automated tests
.github/workflows/dart.yml # Continuous integration workflow
pubspec.yaml               # Dependencies and project configuration
```

## Testing and Continuous Integration

Before submitting changes, format modified Dart files and run:

```bash
flutter analyze
flutter test
```

GitHub Actions runs dependency installation, static analysis and automated tests. The supplied workflow generates a temporary Firebase configuration for CI; this is not a working production Firebase connection.

Manual testing should cover authentication, role-based event visibility, attendance confirmation and cancellation, event expiry, map markers, event approval and user management. Passing automated checks alone does not establish that all Firebase integrations work correctly.

## Sustainability

ByteChew is designed to contribute to the following United Nations Sustainable Development Goals (SDGs):

| SDG | Contribution |
| --- | --- |
| SDG 4 – Quality Education | Improve discovery of educational events, workshops and learning opportunities. |
| SDG 10 – Reduced Inequalities | Support eligible public participation and accessible interface options, including readable text and theme selection. |
| SDG 12 – Responsible Consumption and Production | Encourage digital posters and paperless attendance registration. |

Role-based queries and paginated account retrieval help limit unnecessary database reads. Modular source code and setup documentation support future maintenance. The project aims to minimise operating costs through efficient resource use and available free-tier quotas, subject to Firebase service requirements.

## Contributing

Team members should use feature or fix branches rather than committing directly to `main`.

```bash
git switch main
git pull origin main
git switch -c feature/your-feature-name
```

After implementing and testing changes, stage only the relevant files:

```bash
git add <modified-file>
git commit -m "feat: describe your changes"
git push -u origin feature/your-feature-name
```

Open a pull request targeting `main`, describe the changes and testing performed, and request a team review. Keep local configuration files out of commits.

## Project Team

Developed by **Group 02, Team 21** for TMA3084 at Universiti Malaysia Sarawak (UNIMAS).

## References

- [Flutter documentation](https://docs.flutter.dev/)
- [Firebase for Flutter](https://firebase.google.com/docs/flutter/setup)
- [OpenStreetMap](https://www.openstreetmap.org/)
- [United Nations Sustainable Development Goals](https://sdgs.un.org/goals)
