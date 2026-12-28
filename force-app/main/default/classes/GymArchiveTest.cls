/**
 * @description Unit tests for GymArchiveBatch, GymArchiveScheduler, and GymReactivationService.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions')
@IsTest
private class GymArchiveTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);

        List<Contact> expiredMembers = TestDataFactory.createMembers(
            1,
            'Expired',
            Date.today().addDays(-90),
            false
        );
        expiredMembers[0].MailingStreet = '123 MG Road';
        expiredMembers[0].MailingCity = 'Bengaluru';
        expiredMembers[0].MailingState = 'Karnataka';
        expiredMembers[0].MailingPostalCode = '560001';
        expiredMembers[0].MailingCountry = 'India';
        insert expiredMembers;

        List<Membership__c> plans = TestDataFactory.createMemberships(
            expiredMembers,
            '1 Month',
            'Expired',
            Date.today().addDays(-120),
            Date.today().addDays(-90),
            1500,
            true
        );
        TestDataFactory.createPayments(plans, 1500, 'UPI', Date.today().addDays(-120), true);
        TestDataFactory.createHealthAssessments(
            expiredMembers,
            175,
            78,
            Date.today().addDays(-120),
            true
        );

        // Re-mark Expired after roll-up recalculates
        expiredMembers[0].Payment_Status__c = 'Expired';
        expiredMembers[0].Membership_End_Date__c = Date.today().addDays(-90);
        update expiredMembers;

        TestDataFactory.createMembers(1, 'Active', Date.today().addDays(30), true);
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void executeBatch_archivesAndDeletesExpiredMembers_whenEligible() {
        User adminUser = getAdminUser();
        Contact expiredMember = [
            SELECT Id
            FROM Contact
            WHERE Payment_Status__c = 'Expired'
            LIMIT 1
        ];

        System.runAs(adminUser) {
            Test.startTest();
            Database.executeBatch(new GymArchiveBatch(), 50);
            String jobId = System.schedule('Test Gym Archive Monthly', '0 0 2 1 * ?', new GymArchiveScheduler());
            Test.stopTest();

            Assert.isNotNull(jobId, 'Scheduled job ID should not be null.');
            List<Contact> remaining = [SELECT Id FROM Contact WHERE Id = :expiredMember.Id];
            Assert.areEqual(0, remaining.size(), 'Expired member with 0 due should be purged from Hot storage.');
        }
    }

    @IsTest
    static void executeBatch_archives200ExpiredMembers_whenBulkRun() {
        User adminUser = getAdminUser();
        // @TestSetup already creates 1 eligible Expired member; add 199 for an exact 200-record batch scope
        List<Contact> bulkExpired = TestDataFactory.createMembers(
            199,
            'Expired',
            Date.today().addDays(-90),
            true
        );
        Assert.areEqual(199, bulkExpired.size(), 'Expected 199 additional expired members for 200-record bulk test.');

        System.runAs(adminUser) {
            Test.startTest();
            Database.executeBatch(new GymArchiveBatch(), 200);
            Test.stopTest();

            Integer remainingExpired = [
                SELECT COUNT()
                FROM Contact
                WHERE Payment_Status__c = 'Expired'
                  AND Membership_End_Date__c < LAST_N_DAYS:60
            ];
            Assert.areEqual(0, remainingExpired, 'All 200 eligible expired members should be archived and deleted.');
        }
    }

    @IsTest
    static void executeBatch_skipsEmptyScopeAndBlankPhone_whenEdgeCasesOccur() {
        User adminUser = getAdminUser();
        Contact blankPhoneMember = TestDataFactory.createMembers(1, 'Expired', Date.today().addDays(-90), false)[0];
        blankPhoneMember.Phone = null;
        blankPhoneMember.MailingStreet = String.valueOf('A').repeat(250);
        blankPhoneMember.MailingCity = 'CityName';
        insert blankPhoneMember;

        System.runAs(adminUser) {
            Test.startTest();
            GymArchiveBatch batch = new GymArchiveBatch();
            batch.execute(null, new List<Contact>());
            batch.execute(null, new List<Contact>{ blankPhoneMember });
            batch.finish(null);
            Test.stopTest();

            List<Contact> stillExists = [SELECT Id FROM Contact WHERE Id = :blankPhoneMember.Id];
            Assert.areEqual(1, stillExists.size(), 'Member with blank phone should be skipped from archival.');
        }
    }

    @IsTest
    static void searchMemberByPhone_returnsHotAndColdTiers_whenQueried() {
        User adminUser = getAdminUser();
        Contact hotMember = [
            SELECT Id, Phone
            FROM Contact
            WHERE Payment_Status__c = 'Active'
            LIMIT 1
        ];

        Map<String, Object> profileMap = new Map<String, Object>{
            'firstName' => 'Cold',
            'lastName' => 'Returning',
            'bloodGroup' => 'O+',
            'dietType' => 'Veg',
            'heightCm' => 175.0,
            'weightKg' => 78.5,
            'targetWeightKg' => 72.0
        };
        GymReactivationService.mockColdMembers = new List<Archived_Member__b>{
            new Archived_Member__b(
                Phone__c = '9123456789',
                Archived_Date__c = Datetime.now().addDays(-10),
                Member_Name__c = 'Cold Returning',
                Last_End_Date__c = Datetime.newInstanceGmt(Date.today().addDays(-70), Time.newInstance(0, 0, 0, 0)),
                Profile_JSON__c = JSON.serialize(profileMap)
            )
        };
        GymReactivationService.mockColdMemberships = new List<Archived_Membership__b>{
            new Archived_Membership__b(Package__c = '3 Month')
        };

        System.runAs(adminUser) {
            Test.startTest();
            GymReactivationService.MemberSearchResult blankRes = GymReactivationService.searchMemberByPhone('');
            GymReactivationService.MemberSearchResult hotRes = GymReactivationService.searchMemberByPhone('+91 ' + hotMember.Phone);
            GymReactivationService.mockColdMembers = null;
            GymReactivationService.mockColdMemberships = null;
            GymReactivationService.MemberSearchResult unmockedNone = GymReactivationService.searchMemberByPhone('9999900000');
            Assert.areEqual('NONE', unmockedNone.storageTier, 'Unmocked cold lookup with no match should return NONE.');
            GymReactivationService.mockColdMembers = new List<Archived_Member__b>{
                new Archived_Member__b(
                    Phone__c = '9123456789',
                    Archived_Date__c = Datetime.now().addDays(-10),
                    Member_Name__c = 'Cold Returning',
                    Last_End_Date__c = Datetime.newInstanceGmt(Date.today().addDays(-70), Time.newInstance(0, 0, 0, 0)),
                    Profile_JSON__c = JSON.serialize(profileMap)
                )
            };
            GymReactivationService.mockColdMemberships = new List<Archived_Membership__b>{
                new Archived_Membership__b(Package__c = '3 Month')
            };
            GymReactivationService.MemberSearchResult coldRes = GymReactivationService.searchMemberByPhone('9123456789');

            GymReactivationService.mockColdMembers = new List<Archived_Member__b>();
            GymReactivationService.MemberSearchResult noneRes = GymReactivationService.searchMemberByPhone('9000000001');
            Test.stopTest();

            Assert.areEqual('NONE', blankRes.storageTier, 'Blank phone should return NONE storage tier.');
            Assert.areEqual('HOT', hotRes.storageTier, 'Existing active member should return HOT storage tier.');
            Assert.areEqual(hotMember.Id, hotRes.contactId, 'HOT lookup should return matching Contact Id.');
            Assert.areEqual('COLD', coldRes.storageTier, 'Archived member should return COLD storage tier.');
            Assert.areEqual('3 Month', coldRes.lastPackage, 'COLD lookup should populate lastPackage.');
            Assert.areEqual('NONE', noneRes.storageTier, 'Unmatched phone should return NONE storage tier.');
        }
    }

    @IsTest
    static void reactivateAndInvocable_restoresColdMemberAndUnpacksJson_whenValid() {
        User adminUser = getAdminUser();
        Map<String, Object> profileMap = new Map<String, Object>{
            'firstName' => 'Cold',
            'bloodGroup' => 'O+',
            'dietType' => 'Veg',
            'heightCm' => 175.0,
            'weightKg' => 78.5,
            'targetWeightKg' => 70.0
        };
        GymReactivationService.mockColdMembers = new List<Archived_Member__b>{
            new Archived_Member__b(
                Phone__c = '9123456789',
                Archived_Date__c = Datetime.now().addDays(-10),
                Member_Name__c = 'Cold Returning',
                Last_End_Date__c = Datetime.newInstanceGmt(Date.today().addDays(-70), Time.newInstance(0, 0, 0, 0)),
                Profile_JSON__c = JSON.serialize(profileMap)
            )
        };

        System.runAs(adminUser) {
            Test.startTest();
            GymReactivationService.PhoneSearchRequest req = new GymReactivationService.PhoneSearchRequest();
            req.phone = '9123456789';
            List<GymReactivationService.ArchivedMemberResult> invResults =
                GymReactivationService.searchArchivedMemberByPhone(
                    new List<GymReactivationService.PhoneSearchRequest>{ req }
                );
            List<GymReactivationService.ArchivedMemberResult> nullInvResults =
                GymReactivationService.searchArchivedMemberByPhone(null);

            Id reactivatedId = GymReactivationService.reactivateMember('9123456789');
            Id idempotentHotId = GymReactivationService.reactivateMember('9123456789');
            Test.stopTest();

            Assert.areEqual(1, invResults.size(), 'Invocable should return one result per request.');
            Assert.isTrue(invResults[0].isFound, 'Invocable should mark archived member as found.');
            Assert.areEqual(175.0, invResults[0].heightCm, 'Height should be unpacked from Profile_JSON__c.');
            Assert.areEqual(78.5, invResults[0].weightKg, 'Weight should be unpacked from Profile_JSON__c.');
            Assert.areEqual(0, nullInvResults.size(), 'Null request list should return empty results.');

            Contact reactivated = [
                SELECT Last_Archived_End_Date__c, Blood_Group__c, LastName
                FROM Contact
                WHERE Id = :reactivatedId
            ];
            Assert.areEqual(Date.today().addDays(-70), reactivated.Last_Archived_End_Date__c, 'Last archived end date should match.');
            Assert.areEqual('O+', reactivated.Blood_Group__c, 'Blood group should be restored.');
            Assert.areEqual('Cold Returning', reactivated.LastName, 'Blank lastName should fallback to Member_Name__c.');
            Assert.areEqual(reactivatedId, idempotentHotId, 'Reactivating an existing Hot member should return existing Id.');
        }
    }

    @IsTest
    static void reactivateMember_throwsAuraHandledException_whenPhoneBlankOrMissing() {
        User adminUser = getAdminUser();
        GymReactivationService.mockColdMembers = new List<Archived_Member__b>();

        System.runAs(adminUser) {
            Test.startTest();
            Boolean threwBlank = false;
            try {
                GymReactivationService.reactivateMember('');
                Assert.fail('Expected AuraHandledException for blank phone.');
            } catch (AuraHandledException ex) {
                threwBlank = true;
            }
            Assert.isTrue(threwBlank, 'Blank phone should throw AuraHandledException.');

            Boolean threwMissing = false;
            try {
                GymReactivationService.reactivateMember('9000000099');
                Assert.fail('Expected AuraHandledException when no archived member exists.');
            } catch (AuraHandledException ex) {
                threwMissing = true;
            }
            Assert.isTrue(threwMissing, 'Missing archived member should throw AuraHandledException.');
            Test.stopTest();
        }
    }
}
