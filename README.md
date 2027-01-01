<div align="center">

# SparkEdu

### One application. Two platforms. Lifelong learning.

**AI-assisted academic management · Professional training · Competency development**

[![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-0175C2?style=flat-square&logo=dart&logoColor=white)](https://dart.dev/)
[![Firebase](https://img.shields.io/badge/Firebase-DD2C00?style=flat-square&logo=firebase&logoColor=white)](https://firebase.google.com/)
[![Netlify](https://img.shields.io/badge/Netlify-00AD9F?style=flat-square&logo=netlify&logoColor=white)](https://www.netlify.com/)
[![SIH 2026](https://img.shields.io/badge/Smart%20India%20Hackathon-2026-354F78?style=flat-square)](https://www.sih.gov.in/)

[Overview](#overview) · [Academic Management](#platform-01--academic-management) · [Capacity Connect](#platform-02--capacity-connect) · [Architecture](#system-architecture) · [Getting Started](#getting-started)

</div>

---

## Overview

**SparkEdu** is a modular Flutter application designed to connect formal education with continuous professional development. It brings academic operations, AI-assisted learning, organizational training and competency management into a single application, while keeping each platform's roles, workflows and data distinct.

The project addresses two complementary Smart India Hackathon 2026 problem statements. The academic platform is the existing implementation; Capacity Connect is the planned second development phase.

| | Platform 01 | Platform 02 |
|---|---|---|
| **Name** | Academic Management | Career & Capacity Development — Capacity Connect |
| **Problem statement** | SIH26207 | SIH26075 |
| **Focus** | Smart education and campus workflows | Organizational training and competency development |
| **Primary users** | Students, Subject Teachers, Mentors, Associate Deans | Trainees, Trainers, Administrators |
| **Status** | Existing implementation; integration and validation ongoing | Planned module; Firebase project prepared |

### Smart India Hackathon 2026

- **Team:** Auralogix
- **Team ID:** 155740 (as recorded for SIH26207)
- **Theme:** Smart Education
- **Category:** Software

---

## Platform 01 — Academic Management

**SIH26207 · Student Innovation — Smart Education**

Academic activities often span disconnected tools for attendance, learning materials, assessment, communication and progress tracking. SparkEdu aims to provide a unified workspace for students and educators, with personalized learning support and role-specific academic workflows.

### Core capabilities

| Area | Capabilities |
|---|---|
| AI-assisted learning | SparkAI doubt assistance, document chat, notes summarization, quiz generation, study planning and learning support |
| Academic activities | Subjects, timetables, study materials, assignments and semester results |
| Attendance | Attendance monitoring, QR-based attendance and attendance registers |
| Student support | Performance analysis, mentor guidance, leave and on-duty workflows |
| Campus communication | Announcements, direct and group messaging, anonymous subject doubts |
| Administration | Student accounts, class and subject management, mentor and teacher workflows, reports |

### Role-based workspaces

| Role | Responsibilities |
|---|---|
| **Student** | View subjects, schedules, attendance and results; access study materials; submit assignments; request leave or on-duty permission; use SparkAI and communication tools. |
| **Subject Teacher** | Manage assigned subjects and classes, attendance, assignments, learning resources, announcements and student performance. |
| **Mentor** | Monitor assigned classes and students, review academic progress, coordinate timetable and subject information, handle permitted requests and provide guidance. |
| **Associate Dean** | Oversee academic records, class creation, student and staff management, approvals, announcements and institution-level reporting. |

> **Implementation note:** These are existing feature areas, not a guarantee that every workflow is production-ready. Class identity rename/delete operations remain disabled, and certain Teacher Management production integrations are pending review.

---

## Platform 02 — Capacity Connect

**SIH26075 · A Digital Capacity Building and Learning Management Portal**

**Problem context:** Ministry of Earth Sciences (MoES) / India Meteorological Department (IMD).

Capacity Connect is the planned Career & Capacity Development platform within SparkEdu. Its purpose is to centralize organizational training, professional profiles, learning resources, assessments, certification monitoring and competency mapping through an accessible digital learning experience.

It is designed as an independent module within the same Flutter application, not a separate application or a job-search-only portal.

### Planned capabilities

| Area | Intended functionality |
|---|---|
| Professional profiles | Qualifications, work experience, interests, skills and certification records |
| Learning management | Course discovery, enrollment, modules, lessons and learning progress |
| Trainer library | Recorded lectures, presentations, documents and categorized training resources |
| Assessments | Subject-wise MCQs, questionnaires, deadlines, submission and performance tracking |
| Competency mapping | Match verified trainer expertise to subject requirements and support administrator decisions |
| Administration | User approvals, role assignment, course oversight, participation and certification reporting |
| Knowledge sharing | Feedback, announcements, achievements and notifications |

### Planned role-based workspaces

| Role | Responsibilities |
|---|---|
| **Trainee** | Maintain a professional profile, enroll in eligible courses, access materials, attempt assessments, review progress and submit feedback. |
| **Trainer** | Maintain an expertise profile, manage assigned training content, upload resources, prepare questionnaires with deadlines and monitor trainee participation and performance. |
| **Admin** | Approve memberships, assign roles, verify trainer competencies, oversee courses and enrollments, monitor assessments and certificates, and publish organizational announcements. |

### Proposed differentiators

- Explainable trainer-to-subject matching using verified qualifications, skills and experience.
- Competency-gap analysis with personalized training recommendations and professional development roadmaps.
- Verifiable digital certificates and competency evidence.
- Optional SparkAI learning guidance with appropriate privacy safeguards.
- Demonstration courses inspired by meteorology, weather observation and operational training needs.

These enhancements are proposed, not implemented or officially endorsed by IMD. The initial priority is the core SIH26075 workflow and secure role authorization.

**Requirements reference:** [SIH26075 problem statement (community-hosted transcription)](https://sjce-sih-2026-problem-statement-exp.vercel.app/ps/SIH26075). Confirm final requirements against the official SIH brief before submission.

---

## System Architecture

The diagram represents the intended dual-platform architecture. Academic Management already has Firebase-backed application services and a separate Netlify backend. Capacity Connect's Firebase integration and role-specific services are planned.

```mermaid
flowchart TD
    APP["SparkEdu · Flutter / Dart"]
    APP --> A["Platform 01 · Academic Management"]
    APP -.-> B["Platform 02 · Capacity Connect (planned)"]
    A --> A1["Student · Teacher · Mentor · Associate Dean"]
    A1 --> AS["Academic services · SparkAI"]
    AS --> AF["Academic Firebase"]
    AS --> N["Netlify backend"]
    B --> B1["Trainee · Trainer · Admin"]
    B1 --> BS["Training · Assessments · Competencies"]
    BS --> BF["Separate development Firebase"]
```

### Technology stack

| Layer | Technology |
|---|---|
| Application | Flutter, Dart |
| Identity and access | Firebase Authentication, role-based permissions, Firebase App Check |
| Data and resources | Cloud Firestore, Firebase Storage integration |
| AI integration | Firebase AI SDK (SparkAI) |
| Backend | Netlify Functions and JavaScript/Node.js services |
| Development and version control | VS Code, Git, GitHub, Firebase Emulator Suite |
| Target experience | Mobile and responsive web; platform-specific validation required |

### Design principles

- One application with independent module navigation and permissions.
- Separate academic and professional-development data boundaries.
- Explicit Firebase app selection if both Firebase projects are used at runtime.
- Trusted backend enforcement for privileged operations, assessment scoring and certificate issuance.
- Modular services, reusable UI components and regression testing of existing features.

---

## Repository Structure

The existing academic development branch contains the following main application areas (abridged):

```text
SparkEdu/
├── lib/
│   ├── ai/
│   ├── models/
│   ├── screens/
│   │   ├── associate_dean/
│   │   ├── auth/
│   │   ├── communication/
│   │   ├── mentor/
│   │   ├── student/
│   │   └── subject_teacher/
│   └── services/
├── android/
├── ios/
├── web/
├── pubspec.yaml
├── pubspec.lock
└── README.md
```

The Capacity Connect module will be added in an isolated feature directory after reviewing the existing entry points and Firebase initialization. Its final folder structure is not yet established.

## Getting Started

### Prerequisites

- Flutter SDK with a compatible Dart version (the updated academic branch specifies Dart `^3.12.2`).
- Git and a supported development environment.
- Android SDK for Android development, or Chrome for web testing.
- Authorized development Firebase configuration and any required backend setup.

### Local development

```bash
git clone https://github.com/maris03dx-bot/SparkEdu.git
cd SparkEdu
git switch sparkedu-updates-20261231
flutter pub get
flutter analyze
```

Configure the application for an authorized development environment before running it. Some features depend on Firebase services and a separately maintained backend; cloning this repository alone does not provision those services or grant access to existing data.

```bash
flutter run
# For web development, when configured:
flutter run -d chrome
```

Run available automated tests with `flutter test` and use Firebase emulators for isolated security and database validation. Never use real student or trainee data for public demonstrations.

### Development branches

| Branch | Purpose |
|---|---|
| [`main`](https://github.com/maris03dx-bot/SparkEdu/tree/main) | Default repository branch |
| [`sparkedu-updates-20261231`](https://github.com/maris03dx-bot/SparkEdu/tree/sparkedu-updates-20261231) | Updated academic module source |
| `feature/career-development` | Proposed branch for Capacity Connect development |

The separate academic backend is maintained outside this Flutter repository. Its configuration is required for backend-dependent workflows.

---

## Development Roadmap

| Milestone | Status |
|---|---|
| Academic platform foundations and role dashboards | Existing |
| Academic workflows and SparkAI integration | Existing; validation ongoing |
| Academic production integration and regression testing | Ongoing / selected features paused |
| Capacity Connect Firebase project preparation | Project created; integration pending |
| Capacity Connect architecture, module entry and secure membership | Planned |
| Course management, trainer library and assessments | Planned |
| Competency mapping, feedback and certification monitoring | Planned |
| Advanced recommendations, analytics and digital credentials | Proposed enhancements |
| Mobile/web end-to-end testing and controlled release | Planned |

## Security & Privacy

SparkEdu's design treats academic and professional-development records as sensitive. Development and release practices must include role-based authorization, Firestore and Storage access controls, input validation, auditability and appropriate isolation of production data.

- Do not commit service-account JSON files, private keys, access tokens, passwords or `.env` secrets.
- Do not include identifiable student or trainee records in repository examples.
- Test security-rule changes against emulators before a reviewed deployment.
- Keep incomplete privileged operations disabled until their integration and safety checks are complete.

## Contributions & Project Ownership

For bug reports or feature suggestions, use [GitHub Issues](https://github.com/maris03dx-bot/SparkEdu/issues). Propose changes through a separate branch and review the impact on both platforms before merging. Repository usage and redistribution are subject to the applicable project terms; no open-source license is asserted by this README.

---

<div align="center">

**SparkEdu · Team Auralogix**

Smart India Hackathon 2026

*Connecting academic learning with lifelong professional growth.*

[View repository](https://github.com/maris03dx-bot/SparkEdu)

</div>
