/**
 * @description Unit tests for GymAttendanceController covering Front-Desk Check-In, Check-Out,
 *              Undo, Holiday marking, legacy JSON compatibility, negative inputs, and 200-member bulk operations.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions')
@IsTest
private class GymAttendanceControllerTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);
        TestDataFactory.createMembers(2, 'Active', true);
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void checkInOutUndoAndExport_updatesMonthlyAttendance_whenValidMember() {
        User adminUser = getAdminUser();
        Contact member = [
            SELECT Id
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
            ORDER BY CreatedDate ASC
            LIMIT 1
        ];
        Date todayDate = Date.today();

        System.runAs(adminUser) {
            Test.startTest();
            GymAttendanceController.MemberAttendanceWrapper checkedIn =
                GymAttendanceController.checkInMember(member.Id, todayDate, '06:15 PM');
            Assert.areEqual('P', checkedIn.status, 'Check-in status should be P.');
            Assert.areEqual('06:15 PM', checkedIn.checkInTime, 'Check-in time should match input.');

            GymAttendanceController.MemberAttendanceWrapper checkedOut =
                GymAttendanceController.checkOutMember(member.Id, todayDate, '07:30 PM');
            Assert.areEqual('07:30 PM', checkedOut.checkOutTime, 'Check-out time should match input.');

            GymAttendanceController.DailyAttendanceResponse resp = GymAttendanceController.getDailyAttendance(null);
            Assert.isFalse(resp.isHoliday, 'Today should not be marked as holiday.');
            Assert.isTrue(resp.members.size() >= 2, 'Expected at least 2 active members.');

            GymAttendanceController.undoCheckIn(member.Id, todayDate);
            Monthly_Attendance__c attAfterUndo = [
                SELECT Total_Present_Days__c
                FROM Monthly_Attendance__c
                WHERE Member__c = :member.Id
                LIMIT 1
            ];
            Assert.areEqual(0, attAfterUndo.Total_Present_Days__c, 'Present days should be 0 after undo.');

            List<Monthly_Attendance__c> exportRows = GymAttendanceController.getMonthlyMatrixForExport('');
            Assert.isTrue(exportRows.size() >= 1, 'Expected at least 1 record for CSV export.');
            Test.stopTest();
        }
    }

    @IsTest
    static void markDateAsHoliday_handles200MembersAndLegacyJson_whenPastDateGiven() {
        User adminUser = getAdminUser();
        List<Contact> bulkMembers = TestDataFactory.createMembers(200, 'Due', true);
        Date pastDate = Date.today().addDays(-2);
        String monthStr = pastDate.month() < 10 ? '0' + pastDate.month() : String.valueOf(pastDate.month());
        String monthYear = pastDate.year() + '-' + monthStr;
        String dayKey = String.valueOf(pastDate.day());

        TestDataFactory.createMonthlyAttendances(
            new List<Contact>{ bulkMembers[0] },
            monthYear,
            '{"' + dayKey + '":"P"}',
            true
        );
        TestDataFactory.createMonthlyAttendances(
            new List<Contact>{ bulkMembers[1] },
            monthYear,
            '{"' + dayKey + '":{"s":"P","in":"07:00"}}',
            true
        );

        System.runAs(adminUser) {
            Test.startTest();
            GymAttendanceController.markDateAsHoliday(pastDate, true);
            GymAttendanceController.DailyAttendanceResponse holidayResp =
                GymAttendanceController.getDailyAttendance(pastDate);
            Assert.isTrue(holidayResp.isHoliday, 'Past date should be flagged as Holiday.');

            GymAttendanceController.markDateAsHoliday(pastDate, false);
            GymAttendanceController.DailyAttendanceResponse clearedResp =
                GymAttendanceController.getDailyAttendance(pastDate);
            Assert.isFalse(clearedResp.isHoliday, 'Holiday flag should be cleared.');
            Test.stopTest();
        }
    }

    @IsTest
    static void attendanceMethods_handleEdgeAndEmptyMemberCases_whenNoActiveMembersOrLogs() {
        User adminUser = getAdminUser();
        Contact member = [
            SELECT Id
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
            ORDER BY CreatedDate ASC
            LIMIT 1
        ];
        Date todayDate = Date.today();

        System.runAs(adminUser) {
            Test.startTest();
            // Undo when no Monthly_Attendance__c record exists yet
            GymAttendanceController.undoCheckIn(member.Id, todayDate);

            // Check-out when Monthly_Attendance__c exists for another day, but not checked in on todayDate
            Date otherDay = todayDate.day() > 1 ? todayDate.addDays(-1) : todayDate.addDays(1);
            GymAttendanceController.checkInMember(member.Id, otherDay, '08:00 AM');
            Boolean threwNotCheckedInDay = false;
            try {
                GymAttendanceController.checkOutMember(member.Id, todayDate, '09:00 AM');
                Assert.fail('Expected AuraHandledException when member is not checked in on targetDate.');
            } catch (AuraHandledException ex) {
                threwNotCheckedInDay = true;
            }
            Assert.isTrue(threwNotCheckedInDay, 'Check-out without check-in on targetDate should throw.');

            // Delete all Active/Due members to exercise empty member branches
            delete [SELECT Id FROM Contact WHERE Payment_Status__c IN ('Active', 'Due')];
            GymAttendanceController.DailyAttendanceResponse emptyResp =
                GymAttendanceController.getDailyAttendance(todayDate);
            Assert.areEqual(0, emptyResp.members.size(), 'Empty member list should return 0 rows.');
            GymAttendanceController.markDateAsHoliday(todayDate, true);
            Test.stopTest();
        }
    }

    @IsTest
    static void attendanceMethods_throwAuraHandledException_whenRequiredInputsNull() {
        User adminUser = getAdminUser();
        Contact member = [
            SELECT Id
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
            ORDER BY CreatedDate ASC
            LIMIT 1
        ];

        System.runAs(adminUser) {
            Test.startTest();
            Boolean threwCheckIn = false;
            try {
                GymAttendanceController.checkInMember(null, Date.today(), '06:00 PM');
                Assert.fail('Expected AuraHandledException for null checkInMember contactId.');
            } catch (AuraHandledException ex) {
                threwCheckIn = true;
            }
            Assert.isTrue(threwCheckIn, 'Null contactId on checkInMember should throw AuraHandledException.');

            Boolean threwCheckOutNull = false;
            try {
                GymAttendanceController.checkOutMember(null, Date.today(), '07:00 PM');
                Assert.fail('Expected AuraHandledException for null checkOutMember contactId.');
            } catch (AuraHandledException ex) {
                threwCheckOutNull = true;
            }
            Assert.isTrue(threwCheckOutNull, 'Null contactId on checkOutMember should throw AuraHandledException.');

            Boolean threwCheckOutNoRecord = false;
            try {
                GymAttendanceController.checkOutMember(member.Id, Date.today(), '07:00 PM');
                Assert.fail('Expected AuraHandledException when no Monthly_Attendance__c record exists.');
            } catch (AuraHandledException ex) {
                threwCheckOutNoRecord = true;
            }
            Assert.isTrue(threwCheckOutNoRecord, 'Check-out with no Monthly_Attendance__c should throw.');

            Boolean threwUndo = false;
            try {
                GymAttendanceController.undoCheckIn(null, Date.today());
                Assert.fail('Expected AuraHandledException for null undoCheckIn contactId.');
            } catch (AuraHandledException ex) {
                threwUndo = true;
            }
            Assert.isTrue(threwUndo, 'Null contactId on undoCheckIn should throw AuraHandledException.');

            Boolean threwHoliday = false;
            try {
                GymAttendanceController.markDateAsHoliday(null, true);
                Assert.fail('Expected AuraHandledException for null markDateAsHoliday targetDate.');
            } catch (AuraHandledException ex) {
                threwHoliday = true;
            }
            Assert.isTrue(threwHoliday, 'Null targetDate on markDateAsHoliday should throw AuraHandledException.');
            Test.stopTest();
        }
    }
}
