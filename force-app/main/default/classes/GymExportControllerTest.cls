/**
 * @description Unit tests for GymExportController covering Monthly Attendance,
 *              Cash Collection (DUE / DUE PAID), and Client Details exports.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions')
@IsTest
private class GymExportControllerTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);

        List<Contact> trainers = TestDataFactory.createTrainers(1, true);
        List<Contact> activeMembers = TestDataFactory.createMembers(3, 'Active', true);

        // Configure member 0 with trainer, address, and external referral
        activeMembers[0].Assigned_Trainer__c = trainers[0].Id;
        activeMembers[0].External_Referral_Name__c = 'Walk-In Promo';
        activeMembers[0].MailingStreet = '10 MG Road';
        activeMembers[0].MailingCity = 'Bengaluru';
        activeMembers[0].MailingState = 'Karnataka';
        activeMembers[0].MailingCountry = 'India';
        activeMembers[0].MailingPostalCode = '560001';
        activeMembers[0].Gender__c = 'Male';
        activeMembers[0].Birthdate = Date.newInstance(1995, 5, 10);

        // Configure member 1 with internal referral
        activeMembers[1].Referred_By__c = activeMembers[0].Id;
        update new List<Contact>{ activeMembers[0], activeMembers[1] };

        // Create an Expired member for includeExpired toggle verification
        List<Contact> expiredMembers = TestDataFactory.createMembers(
            1,
            'Expired',
            Date.today().addDays(-30),
            true
        );

        Date todayDate = Date.today();
        String monthStr = todayDate.month() < 10 ? '0' + todayDate.month() : String.valueOf(todayDate.month());
        String monthYear = todayDate.year() + '-' + monthStr;

        // Seed mixed attendance JSON formats
        TestDataFactory.createMonthlyAttendances(
            new List<Contact>{ activeMembers[0] },
            monthYear,
            '{"1":{"status":"P","in":"06:30 AM"},"2":{"s":"H"}}',
            true
        );
        TestDataFactory.createMonthlyAttendances(
            new List<Contact>{ activeMembers[1] },
            monthYear,
            '{"1":"A"}',
            true
        );

        // Memberships & Payments for Cash Collection tests:
        // 1) Partial payment (Plan = 3000, Paid = 2000 => 1000 DUE)
        List<Membership__c> partialPlan = TestDataFactory.createMemberships(
            new List<Contact>{ activeMembers[0] },
            '3 Month',
            'Active',
            todayDate,
            todayDate.addDays(90),
            3000,
            true
        );
        TestDataFactory.createPayments(partialPlan, 2000, 'UPI', todayDate, true);

        // 2) Multi-payment full paid (Plan = 2000, Paid = 1000 + 1000 => DUE PAID)
        List<Membership__c> splitPaidPlan = TestDataFactory.createMemberships(
            new List<Contact>{ activeMembers[1] },
            '1 Month',
            'Active',
            todayDate,
            todayDate.addDays(30),
            2000,
            true
        );
        TestDataFactory.createPayments(splitPaidPlan, 1000, 'Cash', todayDate, true);
        TestDataFactory.createPayments(splitPaidPlan, 1000, 'UPI', todayDate, true);

        // 3) Single full payment (Plan = 1500, Paid = 1500 => blank due status)
        List<Membership__c> singlePaidPlan = TestDataFactory.createMemberships(
            new List<Contact>{ activeMembers[2] },
            '1 Month',
            'Active',
            todayDate,
            todayDate.addDays(30),
            1500,
            true
        );
        TestDataFactory.createPayments(singlePaidPlan, 1500, 'Card', todayDate, true);

        // Keep expired member explicitly marked Expired
        expiredMembers[0].Payment_Status__c = 'Expired';
        update expiredMembers;
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void getMonthlyAttendanceExport_returnsParsedMatrix_whenMixedJsonFormatsExist() {
        User adminUser = getAdminUser();
        Date todayDate = Date.today();

        System.runAs(adminUser) {
            Test.startTest();
            GymExportController.MonthlyAttendanceExportWrapper res =
                GymExportController.getMonthlyAttendanceExport(todayDate.year(), todayDate.month());
            Test.stopTest();

            Assert.areEqual(todayDate.year(), res.year, 'Returned year should match requested year.');
            Assert.areEqual(todayDate.month(), res.month, 'Returned month should match requested month.');
            Assert.areEqual(
                Date.daysInMonth(todayDate.year(), todayDate.month()),
                res.daysInMonth,
                'Days in month should match calendar days.'
            );
            Assert.areEqual(3, res.rows.size(), 'Should return all 3 active/due members.');

            Boolean foundObjEntry = false;
            Boolean foundLegacyEntry = false;
            Boolean foundPlainEntry = false;
            for (GymExportController.MemberAttendanceRow row : res.rows) {
                if (row.dailyStatusMap.get('1') == 'P') {
                    foundObjEntry = true;
                }
                if (row.dailyStatusMap.get('2') == 'H') {
                    foundLegacyEntry = true;
                }
                if (row.dailyStatusMap.get('1') == 'A') {
                    foundPlainEntry = true;
                }
            }
            Assert.isTrue(foundObjEntry, 'Should parse object-format status entry.');
            Assert.isTrue(foundLegacyEntry, 'Should parse legacy "s" key entry.');
            Assert.isTrue(foundPlainEntry, 'Should parse plain string status entry.');
        }
    }

    @IsTest
    static void getCashCollectionExport_returnsDueAndDuePaidStatuses_whenPaymentsExist() {
        User adminUser = getAdminUser();
        Date todayDate = Date.today();

        System.runAs(adminUser) {
            Test.startTest();
            List<GymExportController.CashCollectionRow> rows =
                GymExportController.getCashCollectionExport(todayDate.year(), todayDate.month());
            List<GymExportController.CashCollectionRow> emptyRows =
                GymExportController.getCashCollectionExport(2020, 1);
            Test.stopTest();

            Assert.areEqual(4, rows.size(), 'Should return all 4 payments for the current month.');
            Assert.areEqual(0, emptyRows.size(), 'Should return 0 payments for an empty historical month.');

            Boolean hasDue = false;
            Boolean hasDuePaid = false;
            Boolean hasBlank = false;
            for (GymExportController.CashCollectionRow row : rows) {
                if (row.dueStatus == '1000 DUE') {
                    hasDue = true;
                } else if (row.dueStatus == 'DUE PAID') {
                    hasDuePaid = true;
                } else if (String.isBlank(row.dueStatus)) {
                    hasBlank = true;
                }
            }
            Assert.isTrue(hasDue, 'Partial payment membership should report "1000 DUE".');
            Assert.isTrue(hasDuePaid, 'Multi-payment cleared membership should report "DUE PAID".');
            Assert.isTrue(hasBlank, 'Single full payment membership should report blank due status.');
        }
    }

    @IsTest
    static void getClientDetailsExport_filtersExpiredMembers_whenIncludeExpiredToggled() {
        User adminUser = getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            List<GymExportController.ClientDetailsRow> allRows =
                GymExportController.getClientDetailsExport(true);
            List<GymExportController.ClientDetailsRow> activeOnlyRows =
                GymExportController.getClientDetailsExport(false);
            Test.stopTest();

            Assert.areEqual(4, allRows.size(), 'includeExpired=true should return all 4 members.');
            Assert.areEqual(3, activeOnlyRows.size(), 'includeExpired=false should exclude Expired members.');

            Boolean foundExternalReferral = false;
            Boolean foundInternalReferral = false;
            for (GymExportController.ClientDetailsRow r : activeOnlyRows) {
                if (r.referenceName == 'Walk-In Promo') {
                    foundExternalReferral = true;
                    Assert.isTrue(String.isNotBlank(r.address), 'Address should be flattened.');
                    Assert.isTrue(String.isNotBlank(r.trainerName), 'Assigned trainer name should be populated.');
                } else if (String.isNotBlank(r.referenceName) && r.referenceName.startsWith('GymTest')) {
                    foundInternalReferral = true;
                }
            }
            Assert.isTrue(foundExternalReferral, 'Should fallback to External_Referral_Name__c.');
            Assert.isTrue(foundInternalReferral, 'Should populate Referred_By__r.Name.');
        }
    }

    @IsTest
    static void exportMethods_handleEmptyAndInvalidInputs_whenEdgeCasesOccur() {
        User adminUser = getAdminUser();
        Date todayDate = Date.today();

        System.runAs(adminUser) {
            Test.startTest();
            Boolean threwAttendance = false;
            try {
                GymExportController.getMonthlyAttendanceExport(todayDate.year(), 13);
                Assert.fail('Expected AuraHandledException for invalid month 13.');
            } catch (AuraHandledException ex) {
                threwAttendance = true;
            }
            Assert.isTrue(threwAttendance, 'Invalid month should throw AuraHandledException.');

            Boolean threwCash = false;
            try {
                GymExportController.getCashCollectionExport(null, 0);
                Assert.fail('Expected AuraHandledException for null year / month 0.');
            } catch (AuraHandledException ex) {
                threwCash = true;
            }
            Assert.isTrue(threwCash, 'Null year or month 0 should throw AuraHandledException.');

            // Verify empty member branch in getMonthlyAttendanceExport
            delete [SELECT Id FROM Contact WHERE Payment_Status__c IN ('Active', 'Due')];
            GymExportController.MonthlyAttendanceExportWrapper emptyRes =
                GymExportController.getMonthlyAttendanceExport(todayDate.year(), todayDate.month());
            Assert.areEqual(0, emptyRes.rows.size(), 'Should return 0 rows when no active/due members exist.');
            Test.stopTest();
        }
    }

    @IsTest
    static void rangeExports_returnSingleAndCrossYearFinancialYearTabs_whenDataExists() {
        User adminUser = getAdminUser();
        Contact activeMember = [
            SELECT Id
            FROM Contact
            WHERE Payment_Status__c = 'Active'
            LIMIT 1
        ];
        Contact expiredMember = [
            SELECT Id
            FROM Contact
            WHERE Payment_Status__c = 'Expired'
            LIMIT 1
        ];

        // Seed Apr 2025 and Feb 2026 records to verify cross-year FY 2025-26 chronological order
        List<Membership__c> fyPlans = TestDataFactory.createMemberships(
            new List<Contact>{ activeMember },
            '1 Month',
            'Active',
            Date.newInstance(2025, 4, 1),
            Date.newInstance(2025, 4, 30),
            1500,
            true
        );
        TestDataFactory.createPayments(fyPlans, 1500, 'UPI', Date.newInstance(2025, 4, 5), true);
        TestDataFactory.createPayments(fyPlans, 500, 'Cash', Date.newInstance(2026, 2, 10), true);

        TestDataFactory.createMonthlyAttendances(
            new List<Contact>{ activeMember },
            '2025-04',
            '{"1":{"status":"P","in":"07:00 AM"}}',
            true
        );
        TestDataFactory.createMonthlyAttendances(
            new List<Contact>{ expiredMember },
            '2026-02',
            '{"2":"H"}',
            true
        );

        Date todayDate = Date.today();
        System.runAs(adminUser) {
            Test.startTest();
            // Single month Cash & Attendance
            List<GymExportController.MonthSheetWrapper> singleCash =
                GymExportController.getCashCollectionRangeData(
                    todayDate.year(), todayDate.month(), todayDate.year(), todayDate.month()
                );
            List<GymExportController.AttendanceSheetWrapper> singleAtt =
                GymExportController.getAttendanceRangeData(
                    todayDate.year(), todayDate.month(), todayDate.year(), todayDate.month()
                );

            // Cross-year Financial Year: Apr 2025 - Mar 2026
            List<GymExportController.MonthSheetWrapper> fyCash =
                GymExportController.getCashCollectionRangeData(2025, 4, 2026, 3);
            List<GymExportController.AttendanceSheetWrapper> fyAtt =
                GymExportController.getAttendanceRangeData(2025, 4, 2026, 3);
            Test.stopTest();

            Assert.areEqual(1, singleCash.size(), 'Single-month cash export should return 1 tab.');
            Assert.areEqual(1, singleAtt.size(), 'Single-month attendance export should return 1 tab.');

            Assert.isTrue(fyCash.size() >= 2, 'FY cash export should include Apr 2025 and Feb 2026 tabs.');
            Assert.areEqual('APR 2025', fyCash[0].tabName, 'First FY cash tab should be APR 2025.');
            Assert.areEqual('FEB 2026', fyCash[fyCash.size() - 1].tabName, 'Last FY cash tab should be FEB 2026.');

            Assert.isTrue(fyAtt.size() >= 2, 'FY attendance export should include Apr 2025 and Feb 2026 tabs.');
            Assert.areEqual('APR 2025', fyAtt[0].tabName, 'First FY attendance tab should be APR 2025.');
            Assert.areEqual('FEB 2026', fyAtt[fyAtt.size() - 1].tabName, 'Last FY attendance tab should be FEB 2026.');
        }
    }

    @IsTest
    static void rangeExports_handleCustomRangeEmptyAndInvalidInputs_whenEdgeCasesOccur() {
        User adminUser = getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            // Custom Range with no data (Jan 2023 - Mar 2023)
            List<GymExportController.MonthSheetWrapper> emptyCash =
                GymExportController.getCashCollectionRangeData(2023, 1, 2023, 3);
            List<GymExportController.AttendanceSheetWrapper> emptyAtt =
                GymExportController.getAttendanceRangeData(2023, 1, 2023, 3);
            Assert.areEqual(0, emptyCash.size(), 'Empty custom cash range should return 0 tabs.');
            Assert.areEqual(0, emptyAtt.size(), 'Empty custom attendance range should return 0 tabs.');

            // Invalid range (start > end)
            Boolean threwCashRange = false;
            try {
                GymExportController.getCashCollectionRangeData(2026, 5, 2026, 3);
                Assert.fail('Expected AuraHandledException when start > end for cash range.');
            } catch (AuraHandledException ex) {
                threwCashRange = true;
            }
            Assert.isTrue(threwCashRange, 'Reversed cash range should throw AuraHandledException.');

            Boolean threwAttRange = false;
            try {
                GymExportController.getAttendanceRangeData(2027, 1, 2026, 12);
                Assert.fail('Expected AuraHandledException when startYear > endYear for attendance range.');
            } catch (AuraHandledException ex) {
                threwAttRange = true;
            }
            Assert.isTrue(threwAttRange, 'Reversed attendance range should throw AuraHandledException.');
            Test.stopTest();
        }
    }
}
