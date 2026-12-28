/**
 * @description Unit tests for GymArchiveHistoryController covering Cold Storage Big Object queries.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions')
@IsTest
private class GymArchiveHistoryControllerTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);
        TestDataFactory.createMembers(1, 'Active', true);
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void getArchivedHistory_returnsColdStorageRecords_whenMocksProvided() {
        User adminUser = getAdminUser();
        Contact member = [SELECT Id, Phone FROM Contact WHERE RecordType.DeveloperName = 'Member' LIMIT 1];

        GymArchiveHistoryController.mockMembers = new List<Archived_Member__b>{
            new Archived_Member__b(
                Phone__c = member.Phone,
                Archived_Date__c = Datetime.now().addDays(-15),
                Lifetime_Paid__c = 4500
            )
        };
        GymArchiveHistoryController.mockMemberships = new List<Archived_Membership__b>{
            new Archived_Membership__b(
                Member_Phone__c = member.Phone,
                Package__c = '3 Month',
                Membership_Type__c = 'New',
                Status__c = 'Expired',
                Start_Date__c = Datetime.now().addDays(-180),
                End_Date__c = Datetime.now().addDays(-90),
                Plan_Amount__c = 4500
            )
        };
        GymArchiveHistoryController.mockPayments = new List<Archived_Payment__b>{
            new Archived_Payment__b(
                Member_Phone__c = member.Phone,
                Payment_Ref__c = 'PAY-00010',
                Payment_Date__c = Datetime.now().addDays(-180),
                Amount__c = 4500,
                Mode_of_Payment__c = 'UPI',
                Notes__c = 'Archived payment'
            )
        };

        System.runAs(adminUser) {
            Test.startTest();
            GymArchiveHistoryController.ArchiveHistoryWrapper res =
                GymArchiveHistoryController.getArchivedHistory(member.Id);
            Test.stopTest();

            Assert.isTrue(res.hasArchive, 'Expected hasArchive to be true when Big Object mocks are present.');
            Assert.areEqual(4500, res.lifetimePaid, 'Lifetime paid should match archived member snapshot.');
            Assert.areEqual(1, res.memberships.size(), 'Should return 1 archived membership.');
            Assert.areEqual(1, res.payments.size(), 'Should return 1 archived payment.');
        }
    }

    @IsTest
    static void getArchivedHistory_returnsEmpty_whenNullOrNoArchiveExists() {
        User adminUser = getAdminUser();
        Contact member = [SELECT Id FROM Contact WHERE RecordType.DeveloperName = 'Member' LIMIT 1];

        GymArchiveHistoryController.mockMembers = new List<Archived_Member__b>();
        GymArchiveHistoryController.mockMemberships = new List<Archived_Membership__b>();
        GymArchiveHistoryController.mockPayments = new List<Archived_Payment__b>();

        System.runAs(adminUser) {
            Test.startTest();
            GymArchiveHistoryController.ArchiveHistoryWrapper nullRes =
                GymArchiveHistoryController.getArchivedHistory(null);
            GymArchiveHistoryController.ArchiveHistoryWrapper emptyRes =
                GymArchiveHistoryController.getArchivedHistory(member.Id);

            // Exercise real Big Object query paths (mocks null) and blank phone branch
            GymArchiveHistoryController.mockMembers = null;
            GymArchiveHistoryController.mockMemberships = null;
            GymArchiveHistoryController.mockPayments = null;
            GymArchiveHistoryController.ArchiveHistoryWrapper unmockedRes =
                GymArchiveHistoryController.getArchivedHistory(member.Id);

            member.Phone = null;
            update member;
            GymArchiveHistoryController.ArchiveHistoryWrapper blankPhoneRes =
                GymArchiveHistoryController.getArchivedHistory(member.Id);
            Test.stopTest();

            Assert.isFalse(nullRes.hasArchive, 'Null contactId should return hasArchive = false.');
            Assert.isFalse(emptyRes.hasArchive, 'Empty mocks should return hasArchive = false.');
            Assert.isFalse(unmockedRes.hasArchive, 'Unmocked Big Object query in test should return hasArchive = false.');
            Assert.isFalse(blankPhoneRes.hasArchive, 'Blank phone should return hasArchive = false.');
        }
    }
}
