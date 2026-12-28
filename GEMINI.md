# Gym Management — Salesforce DX Guardrails

Always-on architectural and metadata standards for the **Gym Management** Salesforce DX project (`sfdx-project.json` -> `sourceApiVersion: 67.0`).

---

## 1. Target API Version & Metadata Hygiene
- **API Version:** Match `sourceApiVersion` in `sfdx-project.json` (`67.0`, minimum `62.0`) across all Flow, Apex, LWC, and Custom Object metadata files.
- **Descriptions:** Every Custom Object, Custom Field, Record Type, Validation Rule, Flow, and Permission Set MUST include a clear, non-empty `<description>` element.
- **XML Escaping:** Escape `<` and `>` as `&lt;` and `&gt;` inside XML text elements (such as `<description>` and `<errorConditionFormula>`).

## 2. Automation Hierarchy
1. **Before-Save Record-Triggered Flows:** Default choice for same-record field updates, default values, unique composite keys (e.g., `Unique_Member_Month__c`), and parent lookups on the triggering record.
2. **After-Save Record-Triggered Flows:** Use for cross-object updates (e.g., syncing `Contact.Membership_End_Date__c` or `Contact.Payment_Status__c` from `Membership__c` / `Payment__c`).
3. **Apex:** Reserve for complex business logic, JSON parsing/serialization (`Daily_Log_JSON__c`), LWC `@AuraEnabled` controllers, or bulk operations that exceed Flow capabilities.

## 3. Bulkification & Governor Limits
- **No SOQL/DML in Loops:** Never place `Get Records`, `Create Records`, `Update Records`, or `Delete Records` inside Flow loops, and never place SOQL/DML inside Apex `for` loops.
- **Collection Pattern:** Collect IDs/records in lists or maps, query once, and perform a single bulk DML statement outside the loop.

## 4. Security & Sharing
- **Apex Sharing:** Always declare `with sharing` (or `inherited sharing` for reusable service/utility classes) on every Apex class.
- **CRUD/FLS Enforcement:** Always use `WITH USER_MODE` on SOQL queries and `AccessLevel.USER_MODE` (or `Security.stripInaccessible`) on DML operations.

## 5. Schema & Permission Guardrails
- **Reparentable Master-Detail:** Enable `<reparentableMasterDetail>true</reparentableMasterDetail>` on operational Master-Detail fields (such as `Payment__c.Membership__c` and `Payment__c.Member__c`) so records can be corrected or reassigned without delete/recreate.
- **Permission Set:** Always generate and maintain `force-app/main/default/permissionsets/Gym_Manager_Admin.permissionset-meta.xml` granting full CRUD and Field-Level Security (FLS) to all custom objects and custom fields.
- **Storage Awareness:** Keep Developer Edition 5 MB data storage limits in mind—use compact monthly JSON records (`Monthly_Attendance__c`) rather than per-day child records.

## 6. Validation Before Deploy
- **Mandatory Dry-Run:** Always run `sf project deploy start --dry-run` against the target org (`GYM-management`) before executing any final deployment.
- **Strict Dependency Sequence:** Follow the 7-step SFDX deployment order documented in `.agents/skills/salesforce-automation/references/deployment-order.md` when deploying dependent schema and automation.
