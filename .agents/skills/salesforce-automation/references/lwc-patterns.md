# Lightning Home Page & LWC Patterns

Standards for the interactive Gym Manager Home Page (`Home_Page_&_UI_Spec` in `Gym_Management_Salesforce_Data_Model_v2.xlsx`).

## 1. Target & Metadata Configuration
- Expose Home Page LWCs with `<target>lightning__HomePage</target>` in `*.js-meta.xml`.
- Match `<apiVersion>` to `sourceApiVersion` in `sfdx-project.json` (`67.0`).

## 2. Apex Data Access & Reactivity
- **Read Queries:** Annotate read-only Apex methods with `@AuraEnabled(cacheable=true)` and wire them in LWC (`@wire`).
- **Live Refresh:** Store the wired result object (`wiredResult`) and call `refreshApex(this.wiredResult)` immediately after any imperative DML mutation (e.g., logging an installment `Payment__c` or marking daily attendance).
- **Security:** All Apex controller classes must use `with sharing` and `WITH USER_MODE` / `AccessLevel.USER_MODE`.

## 3. Target Home Page Components
- **`gymManagerKpiHeader` (Header — Full Width):**
  - Displays live KPIs: Active Members, Today's Present Count, Total Pending Dues (INR), Returning Members This Month, and a `+ Register New Client` quick action button launching `Register_New_Gym_Member`.
- **`gymAttendanceTracker` (Main Region — Left):**
  - Uses `lightning-tabset` with two tabs:
    1. **Daily Check-In:** Searchable member list, Date Picker, one-click `[P]` / `[A]` / `[H]` buttons, and Due/Expired status badges.
    2. **Monthly Matrix Grid:** 1–31 day grid parsed from `Monthly_Attendance__c.Daily_Log_JSON__c`.
  - **Client-Side CSV/XLSX Export:**
    - `Export Sheet` button parses `Daily_Log_JSON__c` via `JSON.parse()` in JS and pivots it into the 2-row header matrix (`DATE 1-31` + `SUN-MON` weekdays + Member rows) for 1-click `.csv` download (zero dependencies) or `.xlsx` via a Static Resource (SheetJS/ExcelJS).
- **`gymDuePaymentsList` (Right Sidebar — Top):**
  - Lists members where `Total_Pending_Due__c > 0`, sorted by `Membership_End_Date__c ASC`.
  - Includes a `Collect` action to log an installment `Payment__c` and refreshes immediately via `refreshApex()`.
