/**
 * @description Centralized, bulk-friendly test data factory for Gym Management Apex unit tests.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.AvoidBooleanMethodParameters, PMD.ExcessiveParameterList')
@IsTest
public class TestDataFactory {

    private static Integer seqCounter = 0;

    /**
     * @description Creates and optionally inserts Account records.
     */
    public static List<Account> createAccounts(Integer count, Boolean doInsert) {
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            Integer seq = seqCounter++;
            accounts.add(new Account(
                Name = 'Body Zone Branch ' + seq
            ));
        }
        if (doInsert && !accounts.isEmpty()) {
            insert accounts;
        }
        return accounts;
    }

    /**
     * @description Creates and optionally inserts Member Contacts with unique names, phones, and emails.
     */
    public static List<Contact> createMembers(Integer count, String paymentStatus, Boolean doInsert) {
        return createMembers(count, paymentStatus, null, doInsert);
    }

    /**
     * @description Creates and optionally inserts Member Contacts with an explicit Membership_End_Date__c.
     */
    public static List<Contact> createMembers(
        Integer count,
        String paymentStatus,
        Date membershipEndDate,
        Boolean doInsert
    ) {
        Id memberRtId = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName()
            .get('Member')
            .getRecordTypeId();
        List<Contact> members = new List<Contact>();
        for (Integer i = 0; i < count; i++) {
            Integer seq = seqCounter++;
            String suffix = String.valueOf(200000 + seq).right(6);
            members.add(new Contact(
                RecordTypeId = memberRtId,
                FirstName = 'GymTest' + seq,
                LastName = 'Test' + seq,
                Phone = '9876' + suffix,
                Email = 'gymtest' + seq + '@example.com',
                Payment_Status__c = paymentStatus,
                Membership_End_Date__c = membershipEndDate
            ));
        }
        if (doInsert && !members.isEmpty()) {
            Database.DMLOptions dmlOpts = new Database.DMLOptions();
            dmlOpts.DuplicateRuleHeader.allowSave = true;
            Database.insert(members, dmlOpts);
        }
        return members;
    }

    /**
     * @description Creates and optionally inserts Trainer Contacts.
     */
    public static List<Contact> createTrainers(Integer count, Boolean doInsert) {
        Id trainerRtId = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName()
            .get('Trainer')
            .getRecordTypeId();
        List<Contact> trainers = new List<Contact>();
        for (Integer i = 0; i < count; i++) {
            Integer seq = seqCounter++;
            String suffix = String.valueOf(300000 + seq).right(6);
            trainers.add(new Contact(
                RecordTypeId = trainerRtId,
                FirstName = 'Trainer' + seq,
                LastName = 'Coach' + seq,
                Phone = '9765' + suffix,
                Email = 'trainer' + seq + '@example.com'
            ));
        }
        if (doInsert && !trainers.isEmpty()) {
            Database.DMLOptions dmlOpts = new Database.DMLOptions();
            dmlOpts.DuplicateRuleHeader.allowSave = true;
            Database.insert(trainers, dmlOpts);
        }
        return trainers;
    }

    /**
     * @description Creates and optionally inserts Membership__c records for the given Member Contacts.
     */
    public static List<Membership__c> createMemberships(
        List<Contact> members,
        String packageName,
        String status,
        Date startDate,
        Date endDate,
        Decimal planAmount,
        Boolean doInsert
    ) {
        List<Membership__c> memberships = new List<Membership__c>();
        for (Contact member : members) {
            memberships.add(new Membership__c(
                Member__c = member.Id,
                Package__c = packageName,
                Status__c = status,
                Start_Date__c = startDate,
                End_Date__c = endDate,
                Plan_Amount__c = planAmount
            ));
        }
        if (doInsert && !memberships.isEmpty()) {
            insert memberships;
        }
        return memberships;
    }

    /**
     * @description Creates and optionally inserts Payment__c records for the given Membership__c records.
     */
    public static List<Payment__c> createPayments(
        List<Membership__c> memberships,
        Decimal amount,
        String modeOfPayment,
        Date paymentDate,
        Boolean doInsert
    ) {
        List<Payment__c> payments = new List<Payment__c>();
        for (Membership__c m : memberships) {
            payments.add(new Payment__c(
                Membership__c = m.Id,
                Member__c = m.Member__c,
                Amount__c = amount,
                Mode_of_Payment__c = modeOfPayment,
                Payment_Date__c = paymentDate
            ));
        }
        if (doInsert && !payments.isEmpty()) {
            insert payments;
        }
        return payments;
    }

    /**
     * @description Creates and optionally inserts Health_Assessment__c records for the given Member Contacts.
     */
    public static List<Health_Assessment__c> createHealthAssessments(
        List<Contact> members,
        Decimal heightCm,
        Decimal weightKg,
        Date assessmentDate,
        Boolean doInsert
    ) {
        List<Health_Assessment__c> assessments = new List<Health_Assessment__c>();
        for (Contact member : members) {
            assessments.add(new Health_Assessment__c(
                Member__c = member.Id,
                Height_cm__c = heightCm,
                Weight_kg__c = weightKg,
                Assessment_Date__c = assessmentDate
            ));
        }
        if (doInsert && !assessments.isEmpty()) {
            insert assessments;
        }
        return assessments;
    }

    /**
     * @description Creates and optionally inserts Monthly_Attendance__c records for the given Member Contacts.
     */
    public static List<Monthly_Attendance__c> createMonthlyAttendances(
        List<Contact> members,
        String monthYear,
        String dailyLogJson,
        Boolean doInsert
    ) {
        List<Monthly_Attendance__c> attendances = new List<Monthly_Attendance__c>();
        for (Contact member : members) {
            attendances.add(new Monthly_Attendance__c(
                Member__c = member.Id,
                Month_Year__c = monthYear,
                Unique_Member_Month__c = member.Id + '_' + monthYear,
                Daily_Log_JSON__c = dailyLogJson
            ));
        }
        if (doInsert && !attendances.isEmpty()) {
            insert attendances;
        }
        return attendances;
    }

    /**
     * @description Creates and optionally inserts a Standard User assigned the Gym_Manager_Admin Permission Set.
     */
    public static User createAdminUser(Boolean doInsert) {
        Integer seq = seqCounter++;
        Profile stdProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];
        String uniqueToken = String.valueOf(Datetime.now().getTime()) + seq;
        User adminUser = new User(
            FirstName = 'Gym',
            LastName = 'Admin' + seq,
            Alias = ('ga' + seq).left(8),
            Email = 'gymadmin' + uniqueToken + '@example.com',
            Username = 'gymadmin' + uniqueToken + '@bodyzone.test',
            ProfileId = stdProfile.Id,
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_IN',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );

        if (doInsert) {
            System.runAs(new User(Id = UserInfo.getUserId())) {
                insert adminUser;
                List<PermissionSet> psList = [
                    SELECT Id
                    FROM PermissionSet
                    WHERE Name = 'Gym_Manager_Admin'
                    LIMIT 1
                ];
                if (!psList.isEmpty()) {
                    insert new PermissionSetAssignment(
                        AssigneeId = adminUser.Id,
                        PermissionSetId = psList[0].Id
                    );
                }
            }
        }
        return adminUser;
    }
}
