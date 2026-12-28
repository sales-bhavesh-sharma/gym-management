---
name: salesforce-automation
description: Generate, validate, and deploy Salesforce DX metadata (objects, fields, record types, validation rules, flows, Apex, LWC, and permission sets) for the Gym Management org following Well-Architected best practices and strict dependency ordering.
---

# Salesforce Automation & Metadata Workflow

Use this skill whenever creating or updating Salesforce metadata, automation, Apex, or Lightning Web Components in the **Gym Management** workspace.

## Reference Guides
Read the relevant reference before implementing:
- **Deployment sequence:** [references/deployment-order.md](references/deployment-order.md)
- **Known traps & edge cases:** [references/sharp-edges.md](references/sharp-edges.md)
- **Home Page & LWC standards:** [references/lwc-patterns.md](references/lwc-patterns.md)

---

## Step-by-Step Workflow

### 1. Inspect Current Schema & Config
- Read `sfdx-project.json` to confirm `sourceApiVersion` (currently `67.0`; minimum `62.0`).
- Check `force-app/main/default/objects/` for existing objects, fields, record types, and validation rules before generating new components.

### 2. Schema & Metadata Generation
- **Custom Objects & Fields:**
  - Include a clear `<description>` on every object, field, record type, and validation rule.
  - Set `<reparentableMasterDetail>true</reparentableMasterDetail>` on operational Master-Detail relationships (e.g., `Payment__c`).
  - Note: Metadata API forbids `<required>true</required>` on `MasterDetail` fields and forbids top-level `<restricted>` outside `<valueSet>` on `Picklist` fields.
- **Record Types:**
  - Create `Contact` Record Types (`Member`, `Trainer`) before deploying any fields with `LookupFilter` rules referencing `Contact.RecordType.DeveloperName`.

### 3. Automation Design (Flows & Apex)
- **Before-Save Flows** (`<processType>AutoLaunchedFlow</processType>`, `<triggerType>RecordBeforeSave</triggerType>`):
  - `Membership_Before_Save_Returning_Logic`: Link `Previous_Membership__c` and set `Membership_Type__c` (`New`, `Renewal`, `Returning`).
  - `Payment_Before_Save_Sync_Member`: Auto-populate `Payment__c.Member__c` from `Membership__r.Member__c`.
  - `Attendance_Before_Save_Unique_Key`: Set `Unique_Member_Month__c = Member__c + '_' + Month_Year__c`.
- **After-Save & Scheduled Flows:**
  - `Membership_After_Save_Update_Contact`: Sync `Contact.Membership_End_Date__c` and expire prior active plan.
  - `Payment_After_Save_Update_Status`: Update `Contact.Payment_Status__c` (`Due` vs `Active`).
  - `Daily_Membership_Expiry_Check`: Scheduled daily at 12:05 AM to mark expired plans.
- **Apex Controllers:**
  - Use `with sharing`, `WITH USER_MODE`, and bulkified collections (zero SOQL/DML inside loops).

### 4. LWC & UI Components
- Follow [references/lwc-patterns.md](references/lwc-patterns.md) for `gymManagerKpiHeader`, `gymAttendanceTracker` (including client-side CSV/XLSX export), and `gymDuePaymentsList`.

### 5. Permission Set
- Maintain `force-app/main/default/permissionsets/Gym_Manager_Admin.permissionset-meta.xml` granting CRUD + FLS to all custom objects, custom fields, record types, and Apex classes.

### 6. Dry-Run & Phased Deployment
- Follow the strict 7-step order in [references/deployment-order.md](references/deployment-order.md).
- Always run `sf project deploy start --dry-run` before final deployment.
