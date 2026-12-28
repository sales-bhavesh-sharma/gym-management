# Body Zone — Gym Management (Salesforce DX)

A production-ready Salesforce DX application (`sourceApiVersion: 67.0`) for managing gym operations end-to-end — member onboarding, memberships, installment payments, front-desk attendance, printable admission PDFs, multi-tab Excel exports, Big Object cold archiving, automated Apex PMD quality gates, Playwright UI automation, and dual GitHub Actions CI/CD pipelines.

---

## Key Features Implemented

### 1. Member Registration & Reactivation (`Gym_Member_Registration_Flow`)
- Unified Step 0 mobile lookup checking both **Hot `Contact`** records and **Cold `Archived_Member__b`** Big Objects (`GymReactivationService`).
- Deferred single-transaction DML with inline toggles for:
  - Additional Client Details
  - Health Assessment & Diet Plan (live BMI calculation)
  - Membership Plan (auto-calculated end date, stamps `Is_Registration_Membership__c = true` only for brand-new members)
  - Payment Recording (live remaining balance calculation)
  - File & Photo Uploads (**Passport Photo** tagged as `MEMBER_PASSPORT_PHOTO` via `GymMemberPhotoService`, plus supporting ID/medical documents).

### 2. Body Zone Home Page (`Body_Zone_Home_Page`)
- **Action Bar (`gymHomeActionBar`):**
  - `+ Register / Search Client` modal (`gymRegistrationModal`).
  - **Export Sheets** menu generating LWS-safe single/multi-tab `.xlsx` workbooks (`sheetjs` Static Resource) for **Monthly Attendance**, **Cash Collection**, and **Client Details** across Current Month, Specific Month, Indian Financial Year (Apr–Mar), Calendar Year, and Custom Month Range (`GymExportController`).
- **Overview Dashboard (`Body_Zone_Overview_Dashboard`):**
  - Powered by 5 custom reports in `Gym_Management_Reports` and custom report type `Payments_With_Details`.
- **Front-Desk Check-In (`gymDailyAttendance`):**
  - Search-to-check-in, Check-Out timestamps, Undo check-in, bulk Mark/Remove Holiday for today or any past date, and clickable `Due ₹X` badges.
  - Compact 1-record-per-member-per-month JSON storage (`Monthly_Attendance__c.Daily_Log_JSON__c`, `LongTextArea(10000)`).
- **Pending Dues & Payment Collection (`gymDuePaymentsList` + `gymCollectPaymentModal`):**
  - Real-time cross-component refresh via Lightning Message Channel **`GymPaymentSync__c`**.
  - Validated partial/full installment collection (`GymDuePaymentController`).

### 3. Printable Admission Form PDF (`GymMemberRegistrationForm.page`)
- Rendered with Flying Saucer (`renderAs="pdf"`) backed by `GymRegistrationFormController`.
- Displays Body Zone logo (`Body_Zone_Logo`), Registration Number (`Contact.Registration_Number__c`), top-right passport-size photo, health assessment, **first-time registration membership only** (`Is_Registration_Membership__c = true`) with its linked payments, rules, and Page 2+ supporting documents.
- Accessible directly from the Registration Flow completion screen and via `gymRegistrationFormButton` on the Member Record Page.

### 4. Cold Storage Archiving (Big Objects)
- Monthly scheduled job (`GymArchiveScheduler` → `GymArchiveBatch`) moves expired, zero-due members (`> 60 days`) into `Archived_Member__b`, `Archived_Membership__b`, and `Archived_Payment__b` (preserving latest height/weight, diet, and emergency details inside `Profile_JSON__c`).
- `gymMemberArchiveHistory` LWC (`GymArchiveHistoryController`) displays historical cold-storage records directly on Contact pages.

### 5. Data Protection & Security
- **7 Standard Validation Rules:**
  - `Contact`: `Valid_Indian_Mobile`, `Valid_DOB`
  - `Membership__c`: `Positive_Plan_Amount`, `Valid_Membership_Dates`
  - `Payment__c`: `Positive_Payment_Amount`, `Valid_Payment_Date`
  - `Health_Assessment__c`: `Valid_Height_And_Weight`
- **Sharing & FLS:** All Apex classes use `with sharing`, `WITH USER_MODE` SOQL, user-mode DML, and `Schema.sObjectType.*.isAccessible()` guards for Big Objects.
- **Permission Set:** `Gym_Manager_Admin` grants full CRUD/FLS, app/tab/record-type visibility, VF/Apex access, `RunFlow`, and `Gym_Member_Registration_Flow` access.

### 6. Automation & Scheduled Jobs
- **8 Active Flows (0 Apex Triggers):**
  - `Gym_Member_Registration_Flow` (Screen Flow)
  - `Attendance_Before_Save_Unique_Key`
  - `Contact_Before_Save_Payment_Status`
  - `Membership_Before_Save_Returning_Logic`
  - `Membership_After_Save_Update_Contact`
  - `Payment_Before_Save_Sync_Member`
  - `Payment_After_Save_Update_Status`
  - `Daily_Membership_Expiry_Check` (Scheduled daily)

---

## Testing & Quality Gates

- **Apex Unit Tests (`TestDataFactory` + 7 `*Test` classes):**
  - 33/33 passing, **96% org-wide coverage** (`>= 95%` gate enforced in CI).
- **Apex PMD (`@salesforce/plugin-code-analyzer`):**
  - **0 violations** across all 17 Apex classes (`code-analyzer.yml`).
- **Playwright E2E & Negative Validation Suite (`tests/e2e/body-zone.spec.js`):**
  - **21 verified tests** (`UI-01` to `UI-21`: 12 positive, 9 negative validation/required-field checks).
  - Enforces a strict runtime **`isScratch`** check — UI tests can **only** execute on scratch orgs, never on the main org.
  - Self-contained seed script (`tests/e2e/seed_e2e_data.apex`) and blank PNG fixtures (`tests/e2e/fixtures/`).

---

## CI/CD Pipelines (GitHub Actions)

| Workflow | Target Branch | Scope |
|---|---|---|
| `.github/workflows/mvp-delta-pipeline.yml` | **`MVP`** | Delta changes (`sfdx-git-delta`), changed Apex PMD, scratch org Playwright UI tests, changed/related Apex tests (`>= 95%`), target org dry-run & deploy, PR auto-merge |
| `.github/workflows/main-full-pipeline.yml` | **`main`** | Full codebase Apex PMD, scratch org full deploy, all 21 Playwright UI tests, full `RunLocalTests` (`>= 95%`), full dry-run validate (and deploy on push to `main`) |

### Required GitHub Secrets
- `SF_DEVHUB_AUTH_URL` — SFDX Auth URL for the Dev Hub org
- `SF_TARGET_AUTH_URL` — SFDX Auth URL for the target Gym Management org
- `SF_SCRATCH_AUTH_URL` *(recommended)* — SFDX Auth URL for a reusable scratch org (prevents hitting the Developer Edition daily scratch org signup limit; if empty/expired, CI automatically creates a new 7-day scratch org).

*(Generate with `sf org auth show-sfdx-auth-url -o GYM-management` or `-o gym-pmd-scratch`.)*

---

## Local Commands

```bash
# Run Apex PMD locally
sf code-analyzer run --config-file code-analyzer.yml --rule-selector pmd:Apex --workspace force-app/main/default/classes

# Run Apex unit tests with code coverage on scratch org
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 15 -o <scratch-alias>

# Run Playwright UI tests on a scratch org (headless / headed)
SF_TARGET_ORG=<scratch-alias> npx playwright test
SF_TARGET_ORG=<scratch-alias> npx playwright test --headed
```

---

## Additional Documentation
- **Technical Design Document:** [docs/TECHNICAL_DESIGN.md](docs/TECHNICAL_DESIGN.md)
- **Component & Coverage Inventory (Excel):** [docs/Gym_Management_Component_Inventory.xlsx](docs/Gym_Management_Component_Inventory.xlsx)
- **Raw PMD Report:** [docs/pmd_report.json](docs/pmd_report.json)
