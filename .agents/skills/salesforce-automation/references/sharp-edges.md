# Salesforce Sharp Edges & Traps to Avoid

## 1. Cross-Object Roll-Up Summary Limitations
- **Trap:** Attempting to create a Roll-Up Summary on `Contact` directly summing `Membership__c.Balance_Due__c` (which is itself a formula or depends on child `Payment__c` roll-ups) fails in Salesforce because Roll-Up Summaries cannot aggregate formula fields that reference another object's roll-up.
- **Solution:** Use dual Master-Detail on `Payment__c` (`Membership__c` Primary + `Member__c` Secondary) so `Contact` natively rolls up `Total_Plan_Amount__c` (`SUM(Membership__c.Plan_Amount__c)`) and `Total_Amount_Paid__c` (`SUM(Payment__c.Amount__c)`), and compute `Contact.Total_Pending_Due__c` as a Formula:
  `MAX(0, BLANKVALUE(Total_Plan_Amount__c, 0) - BLANKVALUE(Total_Amount_Paid__c, 0))`

## 2. Two Master-Detail Fields on the Same Object
- **Trap:** Deploying `Payment__c.Membership__c` and `Payment__c.Member__c` in the same Metadata API transaction triggers:
  `A master-detail field cannot be created while another on the same object is being processed.`
- **Solution:** Deploy `Payment__c.Membership__c` (`relationshipOrder: 0`) first, wait for commit, then deploy `Payment__c.Member__c` (`relationshipOrder: 1`). Also note `relationshipOrder` cannot be altered on an existing Master-Detail field in-place without recreating the field.

## 3. Flow Recursion & Infinite Loops
- **Trap:** An After-Save Flow on `Membership__c` updating `Contact` or `Previous_Membership__c`, paired with an After-Save Flow on `Payment__c` updating `Contact`, can re-trigger Flows unnecessarily.
- **Solution:**
  - Use **Before-Save** Flows for same-record field assignments (`Previous_Membership__c`, `Membership_Type__c`, `Payment__c.Member__c`, `Unique_Member_Month__c`).
  - Use entry criteria (`ISCHANGED` / status checks such as `Status__c = 'Active'` or `Prior.Status__c = 'Active'`) in After-Save Flows so updates only fire when values actually change.

## 4. Developer Org 5 MB Data Storage Limit
- **Trap:** Creating one `Attendance__c` record per member per day consumes ~2 KB per record (~6 MB/month for 100 members), exhausting a 5 MB Developer Edition org in under a month.
- **Solution:** `Monthly_Attendance__c` stores **1 record per member per month** (~200 KB/month for 100 members) with a compact JSON map in `Daily_Log_JSON__c` (`{"1":"P","2":"A","9":"H"}`) and pre-aggregated counts (`Total_Present_Days__c`, `Total_Absent_Days__c`, `Total_Holiday_Days__c`).

## 5. Early-Renewal `Start_Date__c` Edge Case
- **Trap:** When a member renews **before** their current plan expires (`Start_Date__c < Previous_Membership__r.End_Date__c`), `Start_Date__c - Previous_Membership__r.End_Date__c` evaluates to a **negative** number.
- **Solution:** Wrap the difference in `MAX(0, Start_Date__c - Previous_Membership__r.End_Date__c)` in `Gap_Days_Since_Last_Plan__c` so early renewals report `0` gap days and classify cleanly as `Renewal` (`<= 7 days`), never negative.

## 6. Metadata XML Pitfalls
- Never include `<required>true</required>` on `MasterDetail` fields (inherently required).
- Never place `<restricted>` directly under `<CustomField>` for Picklists; it belongs only inside `<valueSet>`.
- Always escape `<` and `>` as `&lt;` and `&gt;` in XML text nodes.
