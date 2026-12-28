# Strict 7-Step SFDX Deployment Order

Salesforce Metadata API enforces strict dependency rules (for example, two Master-Detail fields cannot be created on the same object in a single transaction, and Roll-Up Summaries fail if their target Master-Detail field is not yet committed). Always deploy in this exact 7-step sequence:

## Step 1: Custom Objects
- **Path:** `force-app/main/default/objects/<Object>/<Object>.object-meta.xml`
- **Objects:** `Membership__c`, `Payment__c`, `Health_Assessment__c`, `Monthly_Attendance__c`
- **Target API Version:** `67.0` (minimum `62.0`)

## Step 2: Record Types
- **Path:** `force-app/main/default/objects/Contact/recordTypes/`
- **Components:** `Member.recordType-meta.xml`, `Trainer.recordType-meta.xml`
- **Why:** Must exist before any `LookupFilter` referencing `Contact.RecordType.DeveloperName` is deployed.

## Step 3: Base & Relationship Fields
- **Path:** `force-app/main/default/objects/<Object>/fields/`
- **Order Constraints:**
  1. Deploy `Membership__c.Member__c` (Master-Detail) and `Membership__c.Previous_Membership__c` (Self-Lookup) first.
  2. Deploy `Payment__c.Membership__c` (Primary Master-Detail, `relationshipOrder: 0`).
  3. Deploy `Payment__c.Member__c` (Secondary Master-Detail, `relationshipOrder: 1`) in a **separate** deploy call from `Payment__c.Membership__c`.
  4. Deploy `Health_Assessment__c.Member__c`, `Monthly_Attendance__c.Member__c`, and all standard/base custom fields.

## Step 4: Roll-Up Summary Fields
- **Paths:**
  - `force-app/main/default/objects/Membership__c/fields/Total_Paid__c.field-meta.xml`
  - `force-app/main/default/objects/Contact/fields/Total_Plan_Amount__c.field-meta.xml`
  - `force-app/main/default/objects/Contact/fields/Total_Amount_Paid__c.field-meta.xml`
  - `force-app/main/default/objects/Contact/fields/Last_Payment_Date__c.field-meta.xml`
- **Why:** Master-Detail relationships must already be committed in the org before Roll-Up Summary fields can reference them.

## Step 5: Dependent Formula Fields
- **Paths:**
  - `force-app/main/default/objects/Membership__c/fields/Balance_Due__c.field-meta.xml`
  - `force-app/main/default/objects/Contact/fields/Total_Pending_Due__c.field-meta.xml`
- **Why:** Formulas referencing Roll-Up Summary fields (`Total_Paid__c`, `Total_Plan_Amount__c`, `Total_Amount_Paid__c`) must be deployed after Step 4.

## Step 6: Validation Rules & Flows
- **Paths:**
  - `force-app/main/default/objects/*/validationRules/`
  - `force-app/main/default/flows/`
- **Why:** All referenced objects, record types, relationships, roll-ups, and formulas must exist before validation rules and flows are compiled.

## Step 7: Permission Sets
- **Path:** `force-app/main/default/permissionsets/Gym_Manager_Admin.permissionset-meta.xml`
- **Why:** Grants CRUD + FLS to all newly deployed custom objects, fields, record types, and Apex classes so admins/managers can immediately access them.
