/**
 * @description Unit tests for GymDuePaymentController covering getPendingDues,
 *              getMemberUnpaidMemberships, collectDuePayment, and negative validation paths.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions, PMD.NcssCount')
@IsTest
private class GymDuePaymentControllerTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);

        List<Contact> members = TestDataFactory.createMembers(3, 'Due', true);
        Date todayDate = Date.today();

        // Member 0: 1 unpaid plan (Plan 3000, Paid 1000 => 2000 due)
        List<Membership__c> m0Plans = TestDataFactory.createMemberships(
            new List<Contact>{ members[0] },
            '3 Month',
            'Active',
            todayDate.addDays(-10),
            todayDate.addDays(80),
            3000,
            true
        );
        TestDataFactory.createPayments(m0Plans, 1000, 'PhonePe', todayDate.addDays(-10), true);

        // Member 1: 2 unpaid plans (Plan A: 2000/1000 due, Plan B: 1500/1500 due => 2500 total due)
        List<Membership__c> m1PlanA = TestDataFactory.createMemberships(
            new List<Contact>{ members[1] },
            '1 Month',
            'Active',
            todayDate.addDays(-20),
            todayDate.addDays(10),
            2000,
            true
        );
        TestDataFactory.createPayments(m1PlanA, 1000, 'Cash', todayDate.addDays(-20), true);
        TestDataFactory.createMemberships(
            new List<Contact>{ members[1] },
            '1 Month',
            'Active',
            todayDate.addDays(-5),
            todayDate.addDays(25),
            1500,
            true
        );

        // Member 2: Fully paid (Plan 1500, Paid 1500 => 0 due, should be excluded)
        List<Membership__c> m2Plans = TestDataFactory.createMemberships(
            new List<Contact>{ members[2] },
            '1 Month',
            'Active',
            todayDate,
            todayDate.addDays(30),
            1500,
            true
        );
        TestDataFactory.createPayments(m2Plans, 1500, 'UPI', todayDate, true);
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void getPendingDues_returnsOnlyMembersWithDue_whenMixedBalancesExist() {
        User adminUser = getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            List<GymDuePaymentController.PendingDueMemberWrapper> dues =
                GymDuePaymentController.getPendingDues();
            Test.stopTest();

            Assert.areEqual(2, dues.size(), 'Only 2 members with Total_Pending_Due__c > 0 should be returned.');
            Assert.areEqual(2500, dues[0].totalPendingDue, 'Highest due member should be sorted first.');
            Assert.areEqual(2, dues[0].unpaidMemberships.size(), 'Member with 2 unpaid plans should list both.');
            Assert.areEqual(2000, dues[1].totalPendingDue, 'Second member should have 2000 pending due.');
            Assert.areEqual(1, dues[1].unpaidMemberships.size(), 'Member with 1 unpaid plan should list 1.');
        }
    }

    @IsTest
    static void getMemberUnpaidMemberships_returnsUnpaidPlans_whenContactHasDues() {
        User adminUser = getAdminUser();
        List<GymDuePaymentController.PendingDueMemberWrapper> dues =
            GymDuePaymentController.getPendingDues();
        Id twoPlanMemberId = dues[0].contactId;

        System.runAs(adminUser) {
            Test.startTest();
            List<GymDuePaymentController.UnpaidMembershipOption> options =
                GymDuePaymentController.getMemberUnpaidMemberships(twoPlanMemberId);
            Test.stopTest();

            Assert.areEqual(2, options.size(), 'Should return both unpaid memberships ordered by Start_Date__c.');
            Assert.areEqual(1000, options[0].balanceDue, 'Oldest unpaid plan should appear first.');
        }
    }

    @IsTest
    static void collectDuePayment_updatesBalanceAndCreatesPayment_whenPartialAndFullPaid() {
        User adminUser = getAdminUser();
        List<GymDuePaymentController.PendingDueMemberWrapper> dues =
            GymDuePaymentController.getPendingDues();
        GymDuePaymentController.PendingDueMemberWrapper singlePlanMember = dues[1];
        Id memberId = singlePlanMember.contactId;
        Id membershipId = singlePlanMember.unpaidMemberships[0].membershipId;

        System.runAs(adminUser) {
            Test.startTest();
            // Partial payment: 500 of 2000
            GymDuePaymentController.CollectPaymentResult partialRes =
                GymDuePaymentController.collectDuePayment(
                    membershipId,
                    memberId,
                    500,
                    'PhonePe',
                    null,
                    'Part payment'
                );
            Assert.areEqual(1500, partialRes.updatedBalanceDue, 'Remaining balance due should be 1500.');
            Assert.isTrue(String.isNotBlank(partialRes.paymentNumber), 'Payment number should be returned.');

            // Full remaining payment: 1500 of 1500
            GymDuePaymentController.CollectPaymentResult fullRes =
                GymDuePaymentController.collectDuePayment(
                    membershipId,
                    memberId,
                    1500,
                    'Cash',
                    Date.today(),
                    'Final balance'
                );
            Assert.areEqual(0, fullRes.updatedBalanceDue, 'Remaining balance due should be 0 after full payment.');
            Test.stopTest();
        }
    }

    @IsTest
    static void duePaymentMethods_throwAndHandleEmpty_whenInvalidOrNoDues() {
        User adminUser = getAdminUser();
        List<GymDuePaymentController.PendingDueMemberWrapper> dues =
            GymDuePaymentController.getPendingDues();
        Id memberId = dues[1].contactId;
        Id membershipId = dues[1].unpaidMemberships[0].membershipId;

        System.runAs(adminUser) {
            Test.startTest();
            Boolean threwNullContact = false;
            try {
                GymDuePaymentController.getMemberUnpaidMemberships(null);
                Assert.fail('Expected AuraHandledException for null contactId.');
            } catch (AuraHandledException ex) {
                threwNullContact = true;
            }
            Assert.isTrue(threwNullContact, 'Null contactId should throw AuraHandledException.');

            Boolean threwNullIds = false;
            try {
                GymDuePaymentController.collectDuePayment(null, memberId, 100, 'Cash', Date.today(), '');
                Assert.fail('Expected AuraHandledException for null membershipId.');
            } catch (AuraHandledException ex) {
                threwNullIds = true;
            }
            Assert.isTrue(threwNullIds, 'Null membershipId should throw AuraHandledException.');

            Boolean threwZeroAmount = false;
            try {
                GymDuePaymentController.collectDuePayment(membershipId, memberId, 0, 'Cash', Date.today(), '');
                Assert.fail('Expected AuraHandledException for zero amount.');
            } catch (AuraHandledException ex) {
                threwZeroAmount = true;
            }
            Assert.isTrue(threwZeroAmount, 'Zero amount should throw AuraHandledException.');

            Boolean threwBlankMode = false;
            try {
                GymDuePaymentController.collectDuePayment(membershipId, memberId, 100, '', Date.today(), '');
                Assert.fail('Expected AuraHandledException for blank payment mode.');
            } catch (AuraHandledException ex) {
                threwBlankMode = true;
            }
            Assert.isTrue(threwBlankMode, 'Blank payment mode should throw AuraHandledException.');

            Boolean threwExceedsDue = false;
            try {
                GymDuePaymentController.collectDuePayment(membershipId, memberId, 99999, 'UPI', Date.today(), '');
                Assert.fail('Expected AuraHandledException when amount exceeds Balance_Due__c.');
            } catch (AuraHandledException ex) {
                threwExceedsDue = true;
            }
            Assert.isTrue(threwExceedsDue, 'Amount exceeding Balance_Due__c should throw AuraHandledException.');

            // Delete memberships to verify empty getPendingDues branch and missing membership branch
            delete [SELECT Id FROM Membership__c];
            List<GymDuePaymentController.PendingDueMemberWrapper> emptyDues =
                GymDuePaymentController.getPendingDues();
            Assert.areEqual(0, emptyDues.size(), 'Empty dues should return 0 rows.');

            Boolean threwMissingPlan = false;
            try {
                GymDuePaymentController.collectDuePayment(membershipId, memberId, 100, 'UPI', Date.today(), '');
                Assert.fail('Expected AuraHandledException when membership does not exist.');
            } catch (AuraHandledException ex) {
                threwMissingPlan = true;
            }
            Assert.isTrue(threwMissingPlan, 'Missing membership should throw AuraHandledException.');
            Test.stopTest();
        }
    }
}
