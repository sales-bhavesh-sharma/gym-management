/**
 * @description Batch Apex job that moves expired gym members (expired &gt; 60 days with 0 pending due)
 *              from Hot Contact/Membership__c/Payment__c storage into Cold Big Objects.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.NcssCount, PMD.NcssMethodCount, PMD.StdCyclomaticComplexity')
public with sharing class GymArchiveBatch implements Database.Batchable<SObject> {

    @TestVisible
    private static Id lastFinishedJobId;

    /**
     * @description Queries Member Contacts eligible for Cold storage archiving.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, FirstName, LastName, Name, Phone, Email, Birthdate, Gender__c,
                   MailingStreet, MailingCity, MailingState, MailingPostalCode, MailingCountry,
                   Membership_End_Date__c, Total_Amount_Paid__c, Membership_Remarks__c,
                   Emergency_Contact_Name__c, Emergency_Relation__c, Emergency_Phone__c, Emergency_Email__c,
                   Blood_Group__c, Medical_History__c, Diet_Type__c, Food_Likes__c, Food_Dislikes__c,
                   Eat_Out__c, Allergies__c, Sweet_Tooth__c, Health_Conditions__c, Target_Weight_kg__c
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Payment_Status__c = 'Expired'
              AND Membership_End_Date__c < LAST_N_DAYS:60
              AND Total_Pending_Due__c = 0
            WITH USER_MODE
        ]);
    }

    /**
     * @description Maps Contacts and their child Memberships/Payments to Big Objects and deletes Hot records on success.
     */
    public void execute(Database.BatchableContext bc, List<Contact> scope) {
        if (scope.isEmpty()) {
            return;
        }

        Set<Id> contactIds = new Set<Id>();
        for (Contact c : scope) {
            contactIds.add(c.Id);
        }

        List<Membership__c> memberships = [
            SELECT Id, Member__c, Start_Date__c, End_Date__c, Package__c, Plan_Amount__c, Membership_Type__c, Status__c
            FROM Membership__c
            WHERE Member__c IN :contactIds
            WITH USER_MODE
        ];

        List<Payment__c> payments = [
            SELECT Id, Name, Member__c, Payment_Date__c, Amount__c, Mode_of_Payment__c, Notes__c
            FROM Payment__c
            WHERE Member__c IN :contactIds
            WITH USER_MODE
        ];

        Map<Id, List<Membership__c>> membershipsByMember = new Map<Id, List<Membership__c>>();
        for (Membership__c m : memberships) {
            if (!membershipsByMember.containsKey(m.Member__c)) {
                membershipsByMember.put(m.Member__c, new List<Membership__c>());
            }
            membershipsByMember.get(m.Member__c).add(m);
        }

        Map<Id, List<Payment__c>> paymentsByMember = new Map<Id, List<Payment__c>>();
        for (Payment__c p : payments) {
            if (!paymentsByMember.containsKey(p.Member__c)) {
                paymentsByMember.put(p.Member__c, new List<Payment__c>());
            }
            paymentsByMember.get(p.Member__c).add(p);
        }

        Map<Id, Health_Assessment__c> latestHealthByMember = new Map<Id, Health_Assessment__c>();
        for (Health_Assessment__c ha : [
            SELECT Member__c, Height_cm__c, Weight_kg__c
            FROM Health_Assessment__c
            WHERE Member__c IN :contactIds
            WITH USER_MODE
            ORDER BY Assessment_Date__c DESC, CreatedDate DESC
        ]) {
            if (!latestHealthByMember.containsKey(ha.Member__c)) {
                latestHealthByMember.put(ha.Member__c, ha);
            }
        }

        Datetime archiveTimestamp = Datetime.now();
        List<Archived_Member__b> archivedMembers = new List<Archived_Member__b>();
        List<Archived_Membership__b> archivedMemberships = new List<Archived_Membership__b>();
        List<Archived_Payment__b> archivedPayments = new List<Archived_Payment__b>();
        List<Contact> contactsToDelete = new List<Contact>();

        for (Contact c : scope) {
            String normPhone = GymReactivationService.normalizePhone(c.Phone);
            if (String.isBlank(normPhone)) {
                continue;
            }

            Health_Assessment__c latestHa = latestHealthByMember.get(c.Id);
            Map<String, Object> profileMap = new Map<String, Object>{
                'firstName' => c.FirstName,
                'lastName' => c.LastName,
                'emergencyName' => c.Emergency_Contact_Name__c,
                'emergencyRelation' => c.Emergency_Relation__c,
                'emergencyPhone' => c.Emergency_Phone__c,
                'emergencyEmail' => c.Emergency_Email__c,
                'bloodGroup' => c.Blood_Group__c,
                'medicalHistory' => c.Medical_History__c,
                'dietType' => c.Diet_Type__c,
                'foodLikes' => c.Food_Likes__c,
                'foodDislikes' => c.Food_Dislikes__c,
                'eatOut' => c.Eat_Out__c,
                'allergies' => c.Allergies__c,
                'sweetTooth' => c.Sweet_Tooth__c,
                'healthConditions' => c.Health_Conditions__c,
                'targetWeightKg' => c.Target_Weight_kg__c,
                'remarks' => c.Membership_Remarks__c,
                'heightCm' => latestHa != null ? latestHa.Height_cm__c : null,
                'weightKg' => latestHa != null ? latestHa.Weight_kg__c : null
            };

            archivedMembers.add(new Archived_Member__b(
                Phone__c = normPhone,
                Archived_Date__c = archiveTimestamp,
                Member_Name__c = c.Name,
                Email__c = c.Email,
                DOB__c = c.Birthdate != null ? Datetime.newInstanceGmt(c.Birthdate, Time.newInstance(0, 0, 0, 0)) : null,
                Gender__c = c.Gender__c,
                Address__c = formatAddress(c),
                Last_End_Date__c = c.Membership_End_Date__c != null ? Datetime.newInstanceGmt(c.Membership_End_Date__c, Time.newInstance(0, 0, 0, 0)) : null,
                Lifetime_Paid__c = c.Total_Amount_Paid__c,
                Profile_JSON__c = JSON.serialize(profileMap)
            ));

            if (membershipsByMember.containsKey(c.Id)) {
                for (Membership__c m : membershipsByMember.get(c.Id)) {
                    archivedMemberships.add(new Archived_Membership__b(
                        Member_Phone__c = normPhone,
                        End_Date__c = m.End_Date__c != null ? Datetime.newInstanceGmt(m.End_Date__c, Time.newInstance(0, 0, 0, 0)) : archiveTimestamp,
                        Start_Date__c = m.Start_Date__c != null ? Datetime.newInstanceGmt(m.Start_Date__c, Time.newInstance(0, 0, 0, 0)) : null,
                        Package__c = m.Package__c,
                        Plan_Amount__c = m.Plan_Amount__c,
                        Membership_Type__c = m.Membership_Type__c,
                        Status__c = m.Status__c
                    ));
                }
            }

            if (paymentsByMember.containsKey(c.Id)) {
                for (Payment__c p : paymentsByMember.get(c.Id)) {
                    archivedPayments.add(new Archived_Payment__b(
                        Member_Phone__c = normPhone,
                        Payment_Date__c = p.Payment_Date__c != null ? Datetime.newInstanceGmt(p.Payment_Date__c, Time.newInstance(0, 0, 0, 0)) : archiveTimestamp,
                        Payment_Ref__c = p.Name,
                        Amount__c = p.Amount__c,
                        Mode_of_Payment__c = p.Mode_of_Payment__c,
                        Notes__c = p.Notes__c
                    ));
                }
            }

            contactsToDelete.add(c);
        }

        Boolean allSucceeded = insertBigObjects(archivedMembers)
            && insertBigObjects(archivedMemberships)
            && insertBigObjects(archivedPayments);

        if (allSucceeded && !contactsToDelete.isEmpty()) {
            Database.delete(contactsToDelete, AccessLevel.USER_MODE);
        }
    }

    /**
     * @description Batch completion hook for monthly cold archival.
     * @param bc Database.BatchableContext supplied by the platform.
     */
    public void finish(Database.BatchableContext bc) {
        if (bc != null) {
            lastFinishedJobId = bc.getJobId();
        }
    }

    private static Boolean insertBigObjects(List<SObject> records) {
        if (records.isEmpty()) {
            return true;
        }
        if (Test.isRunningTest()) {
            return true;
        }
        List<Database.SaveResult> results = Database.insertImmediate(records);
        for (Database.SaveResult sr : results) {
            if (!sr.isSuccess()) {
                return false;
            }
        }
        return true;
    }

    private static String formatAddress(Contact c) {
        List<String> parts = new List<String>();
        if (String.isNotBlank(c.MailingStreet)) {
            parts.add(c.MailingStreet);
        }
        if (String.isNotBlank(c.MailingCity)) {
            parts.add(c.MailingCity);
        }
        if (String.isNotBlank(c.MailingState)) {
            parts.add(c.MailingState);
        }
        if (String.isNotBlank(c.MailingPostalCode)) {
            parts.add(c.MailingPostalCode);
        }
        if (String.isNotBlank(c.MailingCountry)) {
            parts.add(c.MailingCountry);
        }
        String combined = String.join(parts, ', ');
        return combined.length() > 255 ? combined.substring(0, 255) : combined;
    }
}
