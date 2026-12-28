/**
 * @description Exposes Cold Storage Big Object history (Archived_Member__b, Archived_Membership__b,
 *              Archived_Payment__b) for display on Contact record pages.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.NcssCount, PMD.StdCyclomaticComplexity')
public with sharing class GymArchiveHistoryController {

    @TestVisible private static List<Archived_Member__b> mockMembers;
    @TestVisible private static List<Archived_Membership__b> mockMemberships;
    @TestVisible private static List<Archived_Payment__b> mockPayments;

    /**
     * @description Wrapper returned to the gymMemberArchiveHistory LWC.
     */
    public class ArchiveHistoryWrapper {
        @AuraEnabled public Boolean hasArchive;
        @AuraEnabled public Datetime archivedDate;
        @AuraEnabled public Decimal lifetimePaid;
        @AuraEnabled public List<ArchivedMembershipRow> memberships;
        @AuraEnabled public List<ArchivedPaymentRow> payments;
    }

    /**
     * @description Row representing one Archived_Membership__b record.
     */
    public class ArchivedMembershipRow {
        @AuraEnabled public String packageName;
        @AuraEnabled public String membershipType;
        @AuraEnabled public String status;
        @AuraEnabled public Date startDate;
        @AuraEnabled public Date endDate;
        @AuraEnabled public Decimal planAmount;
    }

    /**
     * @description Row representing one Archived_Payment__b record.
     */
    public class ArchivedPaymentRow {
        @AuraEnabled public String paymentRef;
        @AuraEnabled public Date paymentDate;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String modeOfPayment;
        @AuraEnabled public String notes;
    }

    /**
     * @description Queries Cold Storage Big Objects matching the Contact's normalized 10-digit phone.
     */
    @AuraEnabled(cacheable=true)
    public static ArchiveHistoryWrapper getArchivedHistory(Id contactId) {
        ArchiveHistoryWrapper res = new ArchiveHistoryWrapper();
        res.hasArchive = false;
        res.memberships = new List<ArchivedMembershipRow>();
        res.payments = new List<ArchivedPaymentRow>();

        if (contactId == null) {
            return res;
        }

        List<Contact> contacts = [
            SELECT Phone
            FROM Contact
            WHERE Id = :contactId
            WITH USER_MODE
            LIMIT 1
        ];
        if (contacts.isEmpty() || String.isBlank(contacts[0].Phone)) {
            return res;
        }

        String normPhone = GymReactivationService.normalizePhone(contacts[0].Phone);
        if (String.isBlank(normPhone)) {
            return res;
        }

        List<Archived_Member__b> coldMembers = queryMembers(normPhone);
        List<Archived_Membership__b> coldPlans = queryMemberships(normPhone);
        List<Archived_Payment__b> coldPays = queryPayments(normPhone);

        if (coldMembers.isEmpty() && coldPlans.isEmpty() && coldPays.isEmpty()) {
            return res;
        }

        res.hasArchive = true;
        if (!coldMembers.isEmpty()) {
            res.archivedDate = coldMembers[0].Archived_Date__c;
            res.lifetimePaid = coldMembers[0].Lifetime_Paid__c;
        }

        for (Archived_Membership__b am : coldPlans) {
            ArchivedMembershipRow row = new ArchivedMembershipRow();
            row.packageName = am.Package__c;
            row.membershipType = am.Membership_Type__c;
            row.status = am.Status__c;
            row.startDate = am.Start_Date__c != null ? am.Start_Date__c.dateGmt() : null;
            row.endDate = am.End_Date__c != null ? am.End_Date__c.dateGmt() : null;
            row.planAmount = am.Plan_Amount__c;
            res.memberships.add(row);
        }

        for (Archived_Payment__b ap : coldPays) {
            ArchivedPaymentRow row = new ArchivedPaymentRow();
            row.paymentRef = ap.Payment_Ref__c;
            row.paymentDate = ap.Payment_Date__c != null ? ap.Payment_Date__c.dateGmt() : null;
            row.amount = ap.Amount__c;
            row.modeOfPayment = ap.Mode_of_Payment__c;
            row.notes = ap.Notes__c;
            res.payments.add(row);
        }

        return res;
    }

    private static List<Archived_Member__b> queryMembers(String normPhone) {
        if (Test.isRunningTest() && mockMembers != null) {
            return mockMembers;
        }
        if (!Schema.sObjectType.Archived_Member__b.isAccessible()) {
            return new List<Archived_Member__b>();
        }
        return [
            SELECT Phone__c, Archived_Date__c, Lifetime_Paid__c
            FROM Archived_Member__b
            WHERE Phone__c = :normPhone
            LIMIT 1
        ];
    }

    private static List<Archived_Membership__b> queryMemberships(String normPhone) {
        if (Test.isRunningTest() && mockMemberships != null) {
            return mockMemberships;
        }
        if (!Schema.sObjectType.Archived_Membership__b.isAccessible()) {
            return new List<Archived_Membership__b>();
        }
        return [
            SELECT Package__c, Membership_Type__c, Status__c, Start_Date__c, End_Date__c, Plan_Amount__c
            FROM Archived_Membership__b
            WHERE Member_Phone__c = :normPhone
            LIMIT 50
        ];
    }

    private static List<Archived_Payment__b> queryPayments(String normPhone) {
        if (Test.isRunningTest() && mockPayments != null) {
            return mockPayments;
        }
        if (!Schema.sObjectType.Archived_Payment__b.isAccessible()) {
            return new List<Archived_Payment__b>();
        }
        return [
            SELECT Payment_Ref__c, Payment_Date__c, Amount__c, Mode_of_Payment__c, Notes__c
            FROM Archived_Payment__b
            WHERE Member_Phone__c = :normPhone
            LIMIT 50
        ];
    }
}
