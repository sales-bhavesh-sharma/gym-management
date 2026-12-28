/**
 * @description LWC Controller providing unified Hot + Cold phone search and 1-click Cold-to-Hot member reactivation.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.AvoidDeeplyNestedIfStmts, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.ExcessivePublicCount, PMD.NcssCount, PMD.NcssMethodCount, PMD.StdCyclomaticComplexity, PMD.TooManyFields')
public with sharing class GymReactivationService {

    @TestVisible
    private static List<Archived_Member__b> mockColdMembers;
    @TestVisible
    private static List<Archived_Membership__b> mockColdMemberships;

    /**
     * @description Wrapper returned to LWC for Hot/Cold phone lookup.
     */
    public class MemberSearchResult {
        @AuraEnabled public String storageTier; // 'HOT', 'COLD', or 'NONE'
        @AuraEnabled public Id contactId;
        @AuraEnabled public String memberName;
        @AuraEnabled public String phone;
        @AuraEnabled public String paymentStatus;
        @AuraEnabled public Date lastEndDate;
        @AuraEnabled public String lastPackage;
    }

    /**
     * @description Invocable input wrapper for Flow phone lookup in Cold storage.
     */
    public class PhoneSearchRequest {
        @InvocableVariable(label='Phone Number' required=true)
        public String phone;
    }

    /**
     * @description Invocable output wrapper returning Cold archived member snapshot and unpacked Profile_JSON__c fields.
     */
    public class ArchivedMemberResult {
        @InvocableVariable(label='Is Found') public Boolean isFound;
        @InvocableVariable(label='Member Name') public String memberName;
        @InvocableVariable(label='First Name') public String firstName;
        @InvocableVariable(label='Last Name') public String lastName;
        @InvocableVariable(label='Email') public String email;
        @InvocableVariable(label='Date of Birth') public Date dob;
        @InvocableVariable(label='Gender') public String gender;
        @InvocableVariable(label='Address') public String address;
        @InvocableVariable(label='Last End Date') public Date lastEndDate;
        @InvocableVariable(label='Profile JSON') public String profileJson;
        @InvocableVariable(label='Emergency Contact Name') public String emergencyContactName;
        @InvocableVariable(label='Emergency Relation') public String emergencyRelation;
        @InvocableVariable(label='Emergency Phone') public String emergencyPhone;
        @InvocableVariable(label='Emergency Email') public String emergencyEmail;
        @InvocableVariable(label='Blood Group') public String bloodGroup;
        @InvocableVariable(label='Diet Type') public String dietType;
        @InvocableVariable(label='Allergies') public String allergies;
        @InvocableVariable(label='Medical History') public String medicalHistory;
        @InvocableVariable(label='Health Conditions') public String healthConditions;
        @InvocableVariable(label='Target Weight (kg)') public Decimal targetWeightKg;
        @InvocableVariable(label='Height (cm)') public Decimal heightCm;
        @InvocableVariable(label='Weight (kg)') public Decimal weightKg;
        @InvocableVariable(label='Remarks') public String remarks;
    }

    /**
     * @description Invocable method for Screen Flows to search Archived_Member__b by normalized 10-digit phone.
     */
    @InvocableMethod(label='Search Archived Member by Phone' description='Queries Archived_Member__b by normalized 10-digit phone and unpacks Profile_JSON__c.')
    public static List<ArchivedMemberResult> searchArchivedMemberByPhone(List<PhoneSearchRequest> requests) {
        List<ArchivedMemberResult> results = new List<ArchivedMemberResult>();
        if (requests == null) {
            return results;
        }
        for (PhoneSearchRequest req : requests) {
            ArchivedMemberResult res = new ArchivedMemberResult();
            res.isFound = false;
            String normPhone = normalizePhone(req != null ? req.phone : null);
            if (String.isNotBlank(normPhone)) {
                List<Archived_Member__b> coldMembers = queryColdMembers(normPhone);
                if (!coldMembers.isEmpty()) {
                    Archived_Member__b am = coldMembers[0];
                    res.isFound = true;
                    res.memberName = am.Member_Name__c;
                    res.email = am.Email__c;
                    res.dob = am.DOB__c != null ? am.DOB__c.dateGmt() : null;
                    res.gender = am.Gender__c;
                    res.address = am.Address__c;
                    res.lastEndDate = am.Last_End_Date__c != null ? am.Last_End_Date__c.dateGmt() : null;
                    res.profileJson = am.Profile_JSON__c;

                    if (String.isNotBlank(am.Profile_JSON__c)) {
                        Map<String, Object> profileMap = (Map<String, Object>) JSON.deserializeUntyped(am.Profile_JSON__c);
                        res.firstName = (String) profileMap.get('firstName');
                        res.lastName = (String) profileMap.get('lastName');
                        res.emergencyContactName = (String) profileMap.get('emergencyName');
                        res.emergencyRelation = (String) profileMap.get('emergencyRelation');
                        res.emergencyPhone = (String) profileMap.get('emergencyPhone');
                        res.emergencyEmail = (String) profileMap.get('emergencyEmail');
                        res.bloodGroup = (String) profileMap.get('bloodGroup');
                        res.dietType = (String) profileMap.get('dietType');
                        res.allergies = (String) profileMap.get('allergies');
                        res.medicalHistory = (String) profileMap.get('medicalHistory');
                        res.healthConditions = (String) profileMap.get('healthConditions');
                        res.remarks = (String) profileMap.get('remarks');
                        if (profileMap.get('targetWeightKg') != null) {
                            res.targetWeightKg = Decimal.valueOf(String.valueOf(profileMap.get('targetWeightKg')));
                        }
                        if (profileMap.get('heightCm') != null) {
                            res.heightCm = Decimal.valueOf(String.valueOf(profileMap.get('heightCm')));
                        }
                        if (profileMap.get('weightKg') != null) {
                            res.weightKg = Decimal.valueOf(String.valueOf(profileMap.get('weightKg')));
                        }
                    }
                    if (String.isBlank(res.lastName) && String.isNotBlank(am.Member_Name__c)) {
                        res.lastName = am.Member_Name__c;
                    }
                }
            }
            results.add(res);
        }
        return results;
    }

    /**
     * @description Normalizes a phone string to its trailing 10 digits for consistent Big Object indexing.
     */
    public static String normalizePhone(String rawPhone) {
        if (String.isBlank(rawPhone)) {
            return '';
        }
        String digits = rawPhone.replaceAll('[^0-9]', '');
        return digits.length() > 10 ? digits.substring(digits.length() - 10) : digits;
    }

    /**
     * @description Searches Hot Contact storage first, then Cold Archived_Member__b storage by normalized phone.
     */
    @AuraEnabled(cacheable=true)
    public static MemberSearchResult searchMemberByPhone(String phone) {
        MemberSearchResult res = new MemberSearchResult();
        res.storageTier = 'NONE';
        String normPhone = normalizePhone(phone);
        if (String.isBlank(normPhone)) {
            return res;
        }
        res.phone = normPhone;

        String likePattern = '%' + normPhone;
        List<Contact> hotContacts = [
            SELECT Id, Name, Phone, Payment_Status__c, Membership_End_Date__c
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Phone LIKE :likePattern
            WITH USER_MODE
            LIMIT 1
        ];

        if (!hotContacts.isEmpty()) {
            Contact c = hotContacts[0];
            res.storageTier = 'HOT';
            res.contactId = c.Id;
            res.memberName = c.Name;
            res.paymentStatus = c.Payment_Status__c;
            res.lastEndDate = c.Membership_End_Date__c;
            return res;
        }

        List<Archived_Member__b> coldMembers = queryColdMembers(normPhone);
        if (!coldMembers.isEmpty()) {
            Archived_Member__b am = coldMembers[0];
            res.storageTier = 'COLD';
            res.memberName = am.Member_Name__c;
            res.lastEndDate = am.Last_End_Date__c != null ? am.Last_End_Date__c.dateGmt() : null;

            List<Archived_Membership__b> coldPlans = queryColdMemberships(normPhone);
            if (!coldPlans.isEmpty()) {
                res.lastPackage = coldPlans[0].Package__c;
            }
        }

        return res;
    }

    /**
     * @description Reactivates an archived member from Cold storage back into Hot Contact storage.
     */
    @AuraEnabled
    public static Id reactivateMember(String phone) {
        String normPhone = normalizePhone(phone);
        if (String.isBlank(normPhone)) {
            throw new AuraHandledException('A valid phone number is required to reactivate a member.');
        }

        // Prevent duplicate Contact if already present in Hot storage
        String likePattern = '%' + normPhone;
        List<Contact> existingHot = [
            SELECT Id
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Phone LIKE :likePattern
            WITH USER_MODE
            LIMIT 1
        ];
        if (!existingHot.isEmpty()) {
            return existingHot[0].Id;
        }

        List<Archived_Member__b> coldMembers = queryColdMembers(normPhone);
        if (coldMembers.isEmpty()) {
            throw new AuraHandledException('No archived member found for phone: ' + normPhone);
        }

        Archived_Member__b am = coldMembers[0];
        Map<String, Object> profileMap = String.isNotBlank(am.Profile_JSON__c)
            ? (Map<String, Object>) JSON.deserializeUntyped(am.Profile_JSON__c)
            : new Map<String, Object>();

        Id memberRtId = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('Member').getRecordTypeId();
        String firstName = (String) profileMap.get('firstName');
        String lastName = (String) profileMap.get('lastName');
        if (String.isBlank(lastName)) {
            lastName = String.isNotBlank(am.Member_Name__c) ? am.Member_Name__c : 'Member ' + normPhone;
        }

        Contact reactivated = new Contact(
            RecordTypeId = memberRtId,
            FirstName = firstName,
            LastName = lastName,
            Phone = normPhone,
            Email = am.Email__c,
            Birthdate = am.DOB__c != null ? am.DOB__c.dateGmt() : null,
            Gender__c = am.Gender__c,
            MailingStreet = am.Address__c,
            Last_Archived_End_Date__c = am.Last_End_Date__c != null ? am.Last_End_Date__c.dateGmt() : null,
            Emergency_Contact_Name__c = (String) profileMap.get('emergencyName'),
            Emergency_Relation__c = (String) profileMap.get('emergencyRelation'),
            Emergency_Phone__c = (String) profileMap.get('emergencyPhone'),
            Emergency_Email__c = (String) profileMap.get('emergencyEmail'),
            Blood_Group__c = (String) profileMap.get('bloodGroup'),
            Medical_History__c = (String) profileMap.get('medicalHistory'),
            Diet_Type__c = (String) profileMap.get('dietType'),
            Food_Likes__c = (String) profileMap.get('foodLikes'),
            Food_Dislikes__c = (String) profileMap.get('foodDislikes'),
            Eat_Out__c = (String) profileMap.get('eatOut'),
            Allergies__c = (String) profileMap.get('allergies'),
            Sweet_Tooth__c = (String) profileMap.get('sweetTooth'),
            Health_Conditions__c = (String) profileMap.get('healthConditions'),
            Target_Weight_kg__c = profileMap.get('targetWeightKg') != null ? Decimal.valueOf(String.valueOf(profileMap.get('targetWeightKg'))) : null,
            Membership_Remarks__c = (String) profileMap.get('remarks')
        );

        Database.insert(reactivated, AccessLevel.USER_MODE);
        return reactivated.Id;
    }

    private static List<Archived_Member__b> queryColdMembers(String normPhone) {
        if (Test.isRunningTest() && mockColdMembers != null) {
            return mockColdMembers;
        }
        if (!Schema.sObjectType.Archived_Member__b.isAccessible()) {
            return new List<Archived_Member__b>();
        }
        return [
            SELECT Phone__c, Archived_Date__c, Member_Name__c, Email__c, DOB__c, Gender__c,
                   Address__c, Last_End_Date__c, Lifetime_Paid__c, Profile_JSON__c
            FROM Archived_Member__b
            WHERE Phone__c = :normPhone
            LIMIT 1
        ];
    }

    private static List<Archived_Membership__b> queryColdMemberships(String normPhone) {
        if (Test.isRunningTest() && mockColdMemberships != null) {
            return mockColdMemberships;
        }
        if (!Schema.sObjectType.Archived_Membership__b.isAccessible()) {
            return new List<Archived_Membership__b>();
        }
        return [
            SELECT Package__c, End_Date__c
            FROM Archived_Membership__b
            WHERE Member_Phone__c = :normPhone
            LIMIT 1
        ];
    }
}
