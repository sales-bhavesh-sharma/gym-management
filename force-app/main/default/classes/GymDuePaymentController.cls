/**
 * @description Apex controller for Pending Dues list and Due Payment collection modal.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.CyclomaticComplexity, PMD.ExcessiveParameterList')
public with sharing class GymDuePaymentController {

    /**
     * @description Wrapper representing a Member Contact with pending dues and unpaid memberships.
     */
    public class PendingDueMemberWrapper {
        @AuraEnabled public Id contactId;
        @AuraEnabled public String memberName;
        @AuraEnabled public String phone;
        @AuraEnabled public Decimal totalPendingDue;
        @AuraEnabled public Date membershipEndDate;
        @AuraEnabled public List<UnpaidMembershipOption> unpaidMemberships;
    }

    /**
     * @description Wrapper representing an unpaid Membership__c plan option.
     */
    public class UnpaidMembershipOption {
        @AuraEnabled public Id membershipId;
        @AuraEnabled public String name;
        @AuraEnabled public String packageName;
        @AuraEnabled public Decimal planAmount;
        @AuraEnabled public Decimal totalPaid;
        @AuraEnabled public Decimal balanceDue;
        @AuraEnabled public Date endDate;
    }

    /**
     * @description Result returned after collecting a due payment.
     */
    public class CollectPaymentResult {
        @AuraEnabled public Id paymentId;
        @AuraEnabled public String paymentNumber;
        @AuraEnabled public Decimal updatedBalanceDue;
    }

    /**
     * @description Returns all Member Contacts with Total_Pending_Due__c > 0 and their unpaid Membership__c records.
     */
    @AuraEnabled(cacheable=true)
    public static List<PendingDueMemberWrapper> getPendingDues() {
        List<Contact> dueContacts = [
            SELECT Id, Name, Phone, Total_Pending_Due__c, Membership_End_Date__c
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Total_Pending_Due__c > 0
            WITH USER_MODE
            ORDER BY Total_Pending_Due__c DESC, Membership_End_Date__c ASC
        ];

        List<PendingDueMemberWrapper> results = new List<PendingDueMemberWrapper>();
        if (dueContacts.isEmpty()) {
            return results;
        }

        Set<Id> contactIds = new Set<Id>();
        for (Contact c : dueContacts) {
            contactIds.add(c.Id);
        }

        Map<Id, List<UnpaidMembershipOption>> plansByMember = new Map<Id, List<UnpaidMembershipOption>>();
        for (Membership__c m : [
            SELECT Id, Name, Member__c, Package__c, Plan_Amount__c, Total_Paid__c, Balance_Due__c, End_Date__c
            FROM Membership__c
            WHERE Member__c IN :contactIds
              AND Balance_Due__c > 0
            WITH USER_MODE
            ORDER BY Start_Date__c ASC
        ]) {
            if (!plansByMember.containsKey(m.Member__c)) {
                plansByMember.put(m.Member__c, new List<UnpaidMembershipOption>());
            }
            plansByMember.get(m.Member__c).add(mapMembershipOption(m));
        }

        for (Contact c : dueContacts) {
            PendingDueMemberWrapper wrapper = new PendingDueMemberWrapper();
            wrapper.contactId = c.Id;
            wrapper.memberName = c.Name;
            wrapper.phone = c.Phone;
            wrapper.totalPendingDue = c.Total_Pending_Due__c != null ? c.Total_Pending_Due__c : 0;
            wrapper.membershipEndDate = c.Membership_End_Date__c;
            wrapper.unpaidMemberships = plansByMember.containsKey(c.Id)
                ? plansByMember.get(c.Id)
                : new List<UnpaidMembershipOption>();
            results.add(wrapper);
        }

        return results;
    }

    /**
     * @description Fetches unpaid Membership__c records (Balance_Due__c > 0) for a specific Contact.
     */
    @AuraEnabled
    public static List<UnpaidMembershipOption> getMemberUnpaidMemberships(Id contactId) {
        if (contactId == null) {
            throw createAuraException('Contact ID is required to fetch unpaid memberships.');
        }

        List<UnpaidMembershipOption> options = new List<UnpaidMembershipOption>();
        for (Membership__c m : [
            SELECT Id, Name, Member__c, Package__c, Plan_Amount__c, Total_Paid__c, Balance_Due__c, End_Date__c
            FROM Membership__c
            WHERE Member__c = :contactId
              AND Balance_Due__c > 0
            WITH USER_MODE
            ORDER BY Start_Date__c ASC
        ]) {
            options.add(mapMembershipOption(m));
        }
        return options;
    }

    /**
     * @description Validates and inserts a Payment__c record against an unpaid Membership__c, returning updated Balance_Due__c.
     */
    @AuraEnabled
    public static CollectPaymentResult collectDuePayment(
        Id membershipId,
        Id contactId,
        Decimal amount,
        String paymentMode,
        Date paymentDate,
        String notes
    ) {
        if (membershipId == null || contactId == null) {
            throw createAuraException('Membership ID and Contact ID are required.');
        }
        if (amount == null || amount <= 0) {
            throw createAuraException('Payment amount must be greater than zero.');
        }
        if (String.isBlank(paymentMode)) {
            throw createAuraException('Mode of payment is required.');
        }

        List<Membership__c> plans = [
            SELECT Id, Member__c, Balance_Due__c
            FROM Membership__c
            WHERE Id = :membershipId
              AND Member__c = :contactId
            WITH USER_MODE
            LIMIT 1
        ];
        if (plans.isEmpty()) {
            throw createAuraException('Matching membership record was not found for this member.');
        }

        Membership__c plan = plans[0];
        Decimal currentDue = plan.Balance_Due__c != null ? plan.Balance_Due__c : 0;
        if (amount > currentDue) {
            throw createAuraException(
                'Payment amount cannot exceed the remaining balance due (' +
                currentDue.stripTrailingZeros().toPlainString() + ').'
            );
        }

        Payment__c newPayment = new Payment__c(
            Membership__c = membershipId,
            Member__c = contactId,
            Amount__c = amount,
            Mode_of_Payment__c = paymentMode,
            Payment_Date__c = paymentDate != null ? paymentDate : Date.today(),
            Notes__c = notes
        );
        Database.insert(newPayment, AccessLevel.USER_MODE);

        Payment__c insertedPayment = [
            SELECT Id, Name
            FROM Payment__c
            WHERE Id = :newPayment.Id
            WITH USER_MODE
            LIMIT 1
        ];
        Membership__c updatedPlan = [
            SELECT Balance_Due__c
            FROM Membership__c
            WHERE Id = :membershipId
            WITH USER_MODE
            LIMIT 1
        ];

        CollectPaymentResult result = new CollectPaymentResult();
        result.paymentId = insertedPayment.Id;
        result.paymentNumber = insertedPayment.Name;
        result.updatedBalanceDue = updatedPlan.Balance_Due__c != null ? updatedPlan.Balance_Due__c : 0;
        return result;
    }

    private static UnpaidMembershipOption mapMembershipOption(Membership__c m) {
        UnpaidMembershipOption opt = new UnpaidMembershipOption();
        opt.membershipId = m.Id;
        opt.name = m.Name;
        opt.packageName = m.Package__c;
        opt.planAmount = m.Plan_Amount__c != null ? m.Plan_Amount__c : 0;
        opt.totalPaid = m.Total_Paid__c != null ? m.Total_Paid__c : 0;
        opt.balanceDue = m.Balance_Due__c != null ? m.Balance_Due__c : 0;
        opt.endDate = m.End_Date__c;
        return opt;
    }

    private static AuraHandledException createAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
