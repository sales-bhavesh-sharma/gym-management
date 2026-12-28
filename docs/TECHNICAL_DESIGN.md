# Gym Management (Body Zone) — Technical Design Document

**Org:** `GYM-management` (`bsavenstar.3c3bd860df41@agentforce.com`)  
**API Version:** `67.0` (`sfdx-project.json` -> `sourceApiVersion`)  
**Last Updated:** 2026-12-25  

---

## 1. Executive Summary

The **Body Zone Gym Management** Salesforce DX application manages member onboarding, memberships, installment payments, daily front-desk check-in/check-out attendance, health assessments, Excel/CSV operational exports, printable admission forms (PDF with passport photo and supporting documents), and automated cold archiving to Salesforce Big Objects to stay comfortably inside Developer Edition 5 MB data storage limits.

### Key Architectural Principles
- **Flow-First Automation Hierarchy:** Before-Save Record-Triggered Flows for same-record updates/keys, After-Save Flows for cross-object rollups/syncs, and Apex reserved for Big Object operations, JSON parsing/serialization, PDF rendering, Excel exports, and LWC controllers.
- **Storage Optimization:** Monthly attendance is stored as a compact JSON map per member per month (`Monthly_Attendance__c.Daily_Log_JSON__c`, `LongTextArea(10000)`), avoiding one record per member per day.
- **Cold Archive Tier:** Expired/inactive member profiles, memberships, and payments are archived monthly to Big Objects (`Archived_Member__b`, `Archived_Membership__b`, `Archived_Payment__b`) and remain searchable for reactivation in the registration flow and on member record pages.
- **Security & Sharing:** All Apex classes use `with sharing` (or `inherited sharing`), `WITH USER_MODE` on SOQL, and user-mode DML (`AccessLevel.USER_MODE` / `Security.stripInaccessible`). Access is centralized in `Gym_Manager_Admin.permissionset-meta.xml`.

---

## 2. Data Model (Hot & Cold Architecture)

```mermaid
erDiagram
    Account ||--o{ Contact : "hosts"
    Contact ||--o{ Membership__c : "holds (Member__c)"
    Contact ||--o{ Health_Assessment__c : "logs (Member__c)"
    Contact ||--o{ Monthly_Attendance__c : "tracks (Member__c)"
    Contact ||--o{ Payment__c : "makes (Member__c)"
    Membership__c ||--o{ Payment__c : "paid via (Membership__c)"
    Contact ||--o{ Contact : "Assigned_Trainer__c / Referred_By__c"
    Archived_Member__b ||--o{ Archived_Membership__b : "archives"
    Archived_Member__b ||--o{ Archived_Payment__b : "archives"
```

| Object | Tier | Custom Fields | Purpose |
|---|---|---:|---|
| `Contact` | Standard (Hot) | 30 | Members (`Member` RecordType) and Trainers (`Trainer` RecordType), demographics, emergency info, health summary, registration number, payment status rollups. |
| `Membership__c` | Custom (Hot) | 13 | Plan records with package, start/end dates, amount, balance due, returning-member flag, and `Is_Registration_Membership__c` flag for first-time registration PDF display. |
| `Payment__c` | Custom (Hot) | 6 | Installment/full payments linked via reparentable Master-Detail to `Membership__c` and `Contact`. |
| `Health_Assessment__c` | Custom (Hot) | 17 | Height, weight, computed BMI, body measurements, and meal plans. |
| `Monthly_Attendance__c` | Custom (Hot) | 7 | One record per member per month (`Unique_Member_Month__c`), storing daily check-in/out/holiday JSON in `Daily_Log_JSON__c`. |
| `Archived_Member__b` | Big Object (Cold) | 10 | Historical member snapshot + packed `Profile_JSON__c` (including latest height/weight, diet, emergency contact). |
| `Archived_Membership__b` | Big Object (Cold) | 7 | Historical membership records moved off Hot storage. |
| `Archived_Payment__b` | Big Object (Cold) | 6 | Historical payment records moved off Hot storage. |

---

## 3. Data Protection & Validation Rules

All 7 custom validation rules protect data across UI, Flows, LWCs, and Data Loader:

| Object | Validation Rule | Purpose |
|---|---|---|
| `Contact` | `Valid_Indian_Mobile` | Enforces 10-digit Indian mobile format (`^[6-9][0-9]{9}$`) on `Phone`. |
| `Contact` | `Valid_DOB` | Ensures `Birthdate` is in the past and minimum age is 12. |
| `Health_Assessment__c` | `Valid_Height_And_Weight` | Prevents zero/negative `Height_cm__c` or `Weight_kg__c`. |
| `Membership__c` | `Positive_Plan_Amount` | Ensures `Plan_Amount__c > 0`. |
| `Membership__c` | `Valid_Membership_Dates` | Ensures `End_Date__c >= Start_Date__c`. |
| `Payment__c` | `Positive_Payment_Amount` | Ensures `Amount__c > 0`. |
| `Payment__c` | `Valid_Payment_Date` | Prevents future `Payment_Date__c`. |

---

## 4. Automation Architecture

### 4.1 Active Flows (8 Total, 0 Apex Triggers)
| Flow API Name | Type | Status | Responsibility |
|---|---|---|---|
| `Gym_Member_Registration_Flow` | Screen Flow | Active | Unified phone lookup (Hot Contact + Cold Archive), deferred DML creation for Contact/Health/Membership/Payment, photo & document uploads, `Is_Registration_Membership__c` stamping for `NEW` members. |
| `Attendance_Before_Save_Unique_Key` | Before-Save | Active | Builds `Unique_Member_Month__c` composite key (`Member__c + '_' + Month_Year__c`). |
| `Contact_Before_Save_Payment_Status` | Before-Save | Active | Keeps `Contact.Payment_Status__c` consistent on Contact saves. |
| `Membership_Before_Save_Returning_Logic` | Before-Save | Active | Classifies returning members (`Is_Returning_Member__c` / `Membership_Type__c`). |
| `Membership_After_Save_Update_Contact` | After-Save | Active | Syncs membership dates and totals back to `Contact`. |
| `Payment_Before_Save_Sync_Member` | Before-Save | Active | Syncs `Payment__c.Member__c` from its parent `Membership__c`. |
| `Payment_After_Save_Update_Status` | After-Save | Active | Updates `Contact.Payment_Status__c` and due totals after payment changes. |
| `Daily_Membership_Expiry_Check` | Scheduled | Active | Daily job (`Daily_Membership_Expiry_Check-1`) marking expired memberships. |

### 4.2 Scheduled Jobs (Gym-Specific Active Jobs in Org)
| Job Name | State | Purpose |
|---|---|---|
| `Daily_Membership_Expiry_Check-1` | `WAITING` | Scheduled Flow checking expired memberships daily. |
| `Gym_Monthly_Cold_Archive` | `WAITING` | Runs `GymArchiveScheduler` -> `GymArchiveBatch` monthly to archive inactive members. |

---

## 5. User Interface & Component Layer

### 5.1 Home Page (`Body_Zone_Home_Page`)
- **Top Action Bar:** `c:gymHomeActionBar` — `+ Register / Search Client` (opens `c:gymRegistrationModal` hosting `Gym_Member_Registration_Flow`) and **Export Sheets** (multi-tab `.xlsx` via `sheetjs` Static Resource).
- **Main Region (2/3):** `Body_Zone_Overview_Dashboard` (backed by 5 reports in `Gym_Management_Reports` and custom report type `Payments_With_Details`).
- **Right Sidebar (1/3):**
  - `c:gymDailyAttendance` — Interactive front-desk search-to-check-in/out, undo, bulk holiday toggle, and clickable `Due ₹X` badge.
  - `c:gymDuePaymentsList` — Pending dues list with quick collect button.
- **Real-Time Sync:** `GymPaymentSync__c` Lightning Message Channel keeps `gymDuePaymentsList` and `gymDailyAttendance` synchronized when a payment is collected via `c:gymCollectPaymentModal`.

### 5.2 Member Record Page (`Gym_Member_Record_Page`)
- `c:gymRegistrationFormButton` — Opens printable Admission Form PDF (`/apex/GymMemberRegistrationForm?id=<ContactId>`).
- `c:gymMemberArchiveHistory` — Displays historical archived memberships and payments from Big Objects via `GymArchiveHistoryController`.
- Full Related Lists for Health Assessments, Memberships, Payments, Monthly Attendance, and Files / Notes & Attachments.

### 5.3 Admission Form PDF (`GymMemberRegistrationForm.page`)
- Rendered via Flying Saucer (`renderAs="pdf"`) backed by `GymRegistrationFormController`.
- Uses `/sfc/servlet.shepherd/version/download/{versionId}` for the Body Zone logo, tagged passport-size photo (`GymMemberPhotoService.PHOTO_TAG`), and supporting document image previews on Page 2+.
- Displays **only** the first-time registration membership (`Is_Registration_Membership__c = true`) and its linked payments; renewals and expired plans are excluded.

---

## 6. Apex Layer & Security

| Production Class | Test Class | Responsibility |
|---|---|---|
| `GymAttendanceController` | `GymAttendanceControllerTest` | Front-desk check-in/out, undo, bulk holiday mark/unmark, JSON log compatibility. |
| `GymDuePaymentController` | `GymDuePaymentControllerTest` | Pending dues query, unpaid membership lookup, validated payment collection. |
| `GymExportController` | `GymExportControllerTest` | Range-based Monthly Attendance, Cash Collection, and Client Details exports. |
| `GymRegistrationFormController` | `GymRegistrationFormControllerTest` | PDF data loader for member, health, first-time registration membership, payments, photo, and docs. |
| `GymMemberPhotoService` | `GymMemberPhotoServiceTest` | Tags uploaded passport photo `ContentVersion` records from the registration flow. |
| `GymArchiveBatch` | `GymArchiveTest` | Batches inactive members, memberships, and payments to Big Objects with health JSON snapshot. |
| `GymArchiveScheduler` | `GymArchiveTest` | `Schedulable` wrapper invoking `GymArchiveBatch`. |
| `GymReactivationService` | `GymArchiveTest` | Invocable Big Object lookup for returning archived members. |
| `GymArchiveHistoryController` | `GymArchiveHistoryControllerTest` | `@AuraEnabled` loader for `gymMemberArchiveHistory` LWC. |
| `TestDataFactory` | *(shared factory)* | Centralized `@IsTest` bulk data factory used across test classes. |

---

## 7. Deployment, Testing & Unused Component Findings

- **Testing Standards:** Enforced by `.agents/rules/apex-testing-standards.md` (`@IsTest private class`, `@TestSetup`, `TestDataFactory`, `Assert.*` only, `Test.startTest()`/`Test.stopTest()`, >= 95% target coverage).
- **Mandatory Validation:** Dry-run (`sf project deploy start --dry-run`) before every deploy (`GEMINI.md` Rule 6).
- **Component Hygiene:** See `docs/Gym_Management_Component_Inventory.xlsx` (Tab `Unused & Inactive`) for org-only UtilityBar FlexiPages, inactive platform Flows, empty repo folders (`aura/`, `triggers/`, `objects/Account/fields/`), and non-gym scheduled jobs.
- **Coverage Note:** `ApexCodeCoverageAggregate` in the org reflects the most recent test executions per class. Re-running `sf apex run test --test-level RunLocalTests --code-coverage` is recommended to refresh aggregate coverage for `GymMemberPhotoService` (currently `0.0%` aggregate), `GymReactivationService` (`3.0%` aggregate), and `GymArchiveBatch` (`90.4%`).
