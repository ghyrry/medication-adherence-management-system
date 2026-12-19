# Medication Management System (MMS)

An Android mobile application developed with Flutter and Firebase to support medication adherence, digital prescription management, and communication between patients and medical staff.

**Final Year Project | Bachelor of Computer Science (Hons) (Artificial Intelligence) | Multimedia University | January 2026**

## Overview

Complex medication schedules and fragmented prescription information can make it difficult for patients to keep track of their treatment. MMS addresses this problem by bringing prescription details, scheduled medication reminders, and intake history into a single mobile application.

The application provides separate interfaces for patients and medical staff. Staff manage prescription records, while patients view their prescribed treatment and record medication intake.

## Key Features

| Patient | Medical staff |
| --- | --- |
| Email and password authentication | Email and password authentication |
| View prescribed medications, dosage and frequency | View and manage patient profiles |
| View medication schedules and receive reminders | Create, edit and delete prescriptions |
| Record medication intake | Review patient prescription history |
| Review medication intake history | Manage professional profile |
| Update personal details and change password | Update account details and change password |

### Core functionality

- **Digital prescription workflow:** Staff create prescription records that are made available to patients through Cloud Firestore.
- **Scheduled medication reminders:** Local notification scheduling is based on the prescribed medication times.
- **Medication adherence tracking:** Patients can record their intake and review their medication history.
- **Real-time data synchronization:** Firebase supports synchronized patient and prescription data.
- **Role-specific navigation:** Separate patient and staff screens organize features around their respective responsibilities.

## Technology Stack

| Technology | Purpose |
| --- | --- |
| Flutter and Dart | Android mobile application development |
| Firebase Authentication | Email/password authentication |
| Cloud Firestore | Cloud-based application data |
| Firebase Cloud Messaging | Messaging dependency |
| Flutter Local Notifications | Scheduled medication reminders |
| GoRouter | Application routing |
| SharedPreferences | Local persistence |
| intl | Date/time and text formatting |
| Android Studio and VS Code | Development and debugging |

The exact resolved package versions are recorded in `pubspec.lock`.

## Application Architecture

MMS uses a feature-based Flutter project structure with Firebase backend services.

```mermaid
flowchart LR
    P[Patient interface] --> APP[Flutter application]
    S[Medical staff interface] --> APP
    APP --> AUTH[Firebase Authentication]
    APP <--> DB[Cloud Firestore]
    APP --> NOTIF[Local notification scheduler]
    NOTIF --> P
```

The diagram shows the main application components, not a guarantee of backend access-control enforcement.

### Project Structure

```text
lib/
├── features/
│   ├── auth/
│   ├── common/
│   ├── patient/
│   ├── shared/
│   └── staff/
├── app_router.dart
├── app_theme.dart
├── main.dart
└── firebase_options.dart  # Generated locally; not committed
android/
pubspec.yaml
pubspec.lock
```

### Firestore Data Model

| Collection | Purpose |
| --- | --- |
| `users` | User profiles and role information |
| `patientIndex` | Patient lookup and identity indexing |
| `prescriptions` | Prescription records |
| `prescriptions/{rxId}/meds` | Medication details associated with a prescription |
| `medLogs` | Medication intake records |

## Screenshots

### Authentication

| Login | Registration |
| :---: | :---: |
| <img src="screenshots/Login.jpg" width="240" alt="Login"> | <img src="screenshots/Register.jpg" width="240" alt="Registration"> |

### Patient Module

| Patient Home | Medication Schedule | Medication History |
| :---: | :---: | :---: |
| <img src="screenshots/Patient-Home.jpg" width="220" alt="Patient Home"> | <img src="screenshots/Schedule.jpg" width="220" alt="Schedule"> | <img src="screenshots/Medication-History.jpg" width="220" alt="Medication History"> |

| Patient Profile |
| :---: |
| <img src="screenshots/Patient-Profile.jpg" width="240" alt="Patient Profile"> |

### Medical Staff Module

| Patient Management | Create Prescription | Edit Prescription |
| :---: | :---: | :---: |
| <img src="screenshots/Patient-Management.jpg" width="220" alt="Patient Management"> | <img src="screenshots/Create-Prescription.jpg" width="220" alt="Create Prescription"> | <img src="screenshots/Edit-Prescription.jpg" width="220" alt="Edit Prescription"> |

| Staff Profile |
| :---: |
| <img src="screenshots/Staff-Profile.jpg" width="240" alt="Staff Profile"> |

## Getting Started

### Prerequisites

- Flutter SDK compatible with the locked dependencies (Dart 3.8 or later within the 3.x series).
- Android Studio, Android SDK and a compatible JDK for the project's Android Gradle configuration.
- An Android device or emulator.
- A separate Firebase development project and internet access for cloud features.

Check your local development tools:

```bash
flutter --version
flutter doctor
```

### 1. Clone the repository

```bash
git clone https://github.com/ghyrry/medication-adherence-management-system.git
cd medication-adherence-management-system
flutter pub get
```

### 2. Configure Firebase

The original Firebase configuration is intentionally excluded from the public portfolio. Create a separate development project in the [Firebase Console](https://console.firebase.google.com/) and enable Email/Password authentication and Cloud Firestore.

Install the [Firebase CLI](https://firebase.google.com/docs/cli), then run:

```bash
firebase login
dart pub global activate flutterfire_cli
flutterfire configure
```

Select your own development Firebase project and the Android platform. Generate `lib/firebase_options.dart` and supply `android/app/google-services.json` from the matching Android app if necessary.

Refer to the [official FlutterFire setup guide](https://firebase.google.com/docs/flutter/setup) for additional platform configuration.

Create synthetic test accounts and compatible Firestore documents for the patient and staff workflows. Configure and test ownership-based and staff-authorized Firestore rules before using the database. Never use unrestricted public rules or actual patient records for a portfolio demonstration. Setup is not fully automated; a clean-clone build and database bootstrap have not yet been independently verified.

### 3. Run the application

```bash
flutter devices
flutter run
```

Grant notification permissions when prompted. Android is the primary tested platform; other platforms have not been validated.

## Testing and Evaluation

The January 2026 FYP report documents the following scenario-based functional evaluation results:

| Test scenario | Reported result |
| --- | --- |
| User login | Pass |
| Patient profile display | Pass |
| Medication record storage and retrieval | Pass |
| Staff prescription creation | Pass |
| Scheduled medication reminders | Pass |
| Medication history display | Pass |

The project also used a pre-development survey of 40 respondents to inform requirements and design decisions. Evaluation used simulated users and limited testing rather than a clinical deployment. These results demonstrate prototype functionality, not proven clinical effectiveness or a production security audit.

## Security and Privacy

MMS includes Firebase Authentication and role-specific application interfaces. However, backend authorization requires further hardening: the existing academic development rules permit broad access by authenticated users. Role-specific UI navigation alone does not enforce database security.

Before any real-world deployment, enforce and test role and record-ownership permissions, protect role assignments against unauthorized modification, and review privacy and data retention controls. Use only fictional data in demonstrations.

## Future Improvements

- Strengthen and automate testing of Firestore authorization rules.
- Provide reproducible demo data and setup scripts.
- Add adherence analytics and more comprehensive automated tests.
- Explore AI-assisted medication information and OCR; these were investigated but were not completed in the submitted implementation due to integration conflicts.
- Conduct broader usability testing and appropriate clinical validation.

## Developer

**Girriejesh A/L Eswaran**  
Bachelor of Computer Science (Hons) (Artificial Intelligence)  
Multimedia University, Malaysia

GitHub: [ghyrry](https://github.com/ghyrry)

## Disclaimer

This is an academic software prototype, not a clinically validated medical product. It does not replace professional healthcare guidance. The university project report is not included in this repository.
