# TrueLap — Precision Athletics Timing & Photo-Finish System

TrueLap is an enterprise-grade track and field timing, photo-finish adjudication, and tournament management platform built with Flutter and Firebase. It supports high-speed 120 FPS frame scrubbing, automated AI torso detection (MediaPipe & OpenCV), hardware photocell / IR gate integration, starter strobe & recall sirens, live stadium TV scoreboards, and enterprise role-based access control (RBAC).

---

## Repository Structure

```
TrueLap/
├── android/               # Android native project and Gradle configuration
├── ios/                   # iOS native project and Xcode workspace
├── macos/                 # macOS native desktop host
├── windows/               # Windows native desktop host
├── linux/                 # Linux native desktop host
├── web/                   # Web application entry point
├── lib/
│   ├── app/               # Main application shell and high-level routing
│   ├── core/              # RBAC, auth, sync engine, hardware adapters, domain models
│   ├── features/          # Photo-finish, Starter, Scoreboard TV, Device Hub, etc.
│   └── main.dart          # Production application entry point
├── test/
│   ├── unit/              # Core algorithmic, FSM, and synchronization unit tests
│   ├── widget/            # Screen rendering and interactive workflow tests
│   └── integration/       # End-to-end race simulation and acceptance tests
├── docs/                  # System architecture, PRD, FSM, and hardware integration specs
├── bitbucket-pipelines.yml# Bitbucket CI/CD pipeline definition
└── .gitignore             # Hardened rules keeping credentials and keystores out of git
```

---

## Prerequisites

- **Flutter SDK**: `>= 3.24.0` (Dart SDK `>= 3.5.0`)
- **Android Studio / Xcode**: Android SDK Platform 34+, iOS Deployment Target 14.0+
- **Firebase Project**: Cloud Firestore, Firebase Authentication, Cloud Storage

---

## Getting Started & Configuration

### 1. Clone the Repository

```bash
git clone <your-bitbucket-repo-url>
cd TrueLap
flutter pub get
```

### 2. Configure Firebase & Sensitive Files

To safeguard production secrets, sensitive credential files are excluded from version control in `.gitignore`. Template files with `.example` extensions are provided:

1. **Android Firebase Configuration**:
   ```bash
   cp android/app/google-services.json.example android/app/google-services.json
   ```
   *Replace the placeholder values in `google-services.json` with your Firebase project credentials downloaded from the Firebase Console.*

2. **iOS Firebase Configuration**:
   ```bash
   cp ios/Runner/GoogleService-Info.plist.example ios/Runner/GoogleService-Info.plist
   ```
   *Download `GoogleService-Info.plist` from your Firebase project console and place it into `ios/Runner/`.*

3. **Android Keystore Signing (Release Builds)**:
   ```bash
   cp android/key.properties.example android/key.properties
   ```
   *Fill in your release keystore path and passwords in `key.properties`.*

4. **Environment Variables**:
   ```bash
   cp .env.example .env
   ```

---

## Verification & Testing

Run static analysis and the automated test suite before pushing commits:

```bash
# Static analysis (zero errors, zero warnings)
flutter analyze

# Execute all 150+ automated unit, widget, and integration tests
flutter test
```

---

## Bitbucket CI/CD Pipeline

The repository includes a ready-to-run `bitbucket-pipelines.yml` configuration:
- Runs `flutter analyze` and `flutter test --coverage` on all branches and pull requests.
- Utilizes Docker image `ghcr.io/cirruslabs/flutter:stable` with cached Pub dependencies.

### Pushing to Bitbucket

If connecting to a new Bitbucket repository:

```bash
# Add or set your Bitbucket remote
git remote set-url origin git@bitbucket.org:<workspace>/truelap.git

# Push main branch
git push -u origin main
```
