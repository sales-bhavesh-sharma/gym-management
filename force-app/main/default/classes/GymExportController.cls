/**
 * @description Apex controller for Body Zone Quick Actions CSV sheet exports:
 *              Monthly Attendance, Cash Collection, and Client Details.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.AvoidBooleanMethodParameters, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.ExcessiveParameterList, PMD.NcssCount, PMD.NcssMethodCount, PMD.StdCyclomaticComplexity, PMD.TooManyFields')
public with sharing class GymExportController {

    private static final List<String> MONTH_ABBRS = new List<String>{
        'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
        'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'
    };

    /**
     * @description Wrapper for Monthly Attendance matrix export.
     */
    public class MonthlyAttendanceExportWrapper {
        @AuraEnabled public Integer year;
        @AuraEnabled public Integer month;
        @AuraEnabled public Integer daysInMonth;
        @AuraEnabled public List<MemberAttendanceRow> rows;
    }

    /**
     * @description Row representing one member's daily attendance map for a month.
     */
    public class MemberAttendanceRow {
        @AuraEnabled public String memberName;
        @AuraEnabled public Map<String, String> dailyStatusMap;
    }

    /**
     * @description Row representing one Payment__c entry in the Cash Collection sheet.
     */
    public class CashCollectionRow {
        @AuraEnabled public Date paymentDate;
        @AuraEnabled public String memberName;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String modeOfPayment;
        @AuraEnabled public String packageName;
        @AuraEnabled public String remark;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public String dueStatus;
    }

    /**
     * @description Wrapper for a single month's Cash Collection tab in a multi-tab workbook.
     */
    public class MonthSheetWrapper {
        @AuraEnabled public String tabName;
        @AuraEnabled public Integer year;
        @AuraEnabled public Integer month;
        @AuraEnabled public List<CashCollectionRow> rows;
    }

    /**
     * @description Wrapper for a single month's Attendance tab in a multi-tab workbook.
     */
    public class AttendanceSheetWrapper {
        @AuraEnabled public String tabName;
        @AuraEnabled public Integer year;
        @AuraEnabled public Integer month;
        @AuraEnabled public Integer daysInMonth;
        @AuraEnabled public List<MemberAttendanceRow> rows;
    }

    /**
     * @description Row representing one Member Contact in the Client Details sheet (18 columns).
     */
    public class ClientDetailsRow {
        @AuraEnabled public String memberName;
        @AuraEnabled public String gender;
        @AuraEnabled public Date dob;
        @AuraEnabled public String phone;
        @AuraEnabled public String address;
        @AuraEnabled public Date doj;
        @AuraEnabled public Date endMembership;
        @AuraEnabled public String paymentStatus;
        @AuraEnabled public String addedBy;
        @AuraEnabled public Date addedDate;
        @AuraEnabled public String statusRemarks;
        @AuraEnabled public String memberNote;
        @AuraEnabled public String trainerName;
        @AuraEnabled public String referenceName;
        @AuraEnabled public String contactPersonName;
        @AuraEnabled public String relation;
        @AuraEnabled public String contactPersonNumber;
        @AuraEnabled public String contactPersonEmail;
    }

    /**
     * @description Returns active Member Contacts and parsed Monthly_Attendance__c daily statuses for a given year/month.
     */
    @AuraEnabled
    public static MonthlyAttendanceExportWrapper getMonthlyAttendanceExport(Integer year, Integer month) {
        if (year == null || month == null || month < 1 || month > 12) {
            throw createAuraException('A valid year and month (1-12) are required for Monthly Attendance export.');
        }

        String monthStr = month < 10 ? '0' + month : String.valueOf(month);
        String monthYear = String.valueOf(year) + '-' + monthStr;
        Integer daysInMonth = Date.daysInMonth(year, month);

        List<Contact> members = [
            SELECT Id, Name
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Payment_Status__c IN ('Active', 'Due')
            WITH USER_MODE
            ORDER BY Name ASC
        ];

        MonthlyAttendanceExportWrapper result = new MonthlyAttendanceExportWrapper();
        result.year = year;
        result.month = month;
        result.daysInMonth = daysInMonth;
        result.rows = new List<MemberAttendanceRow>();

        if (members.isEmpty()) {
            return result;
        }

        Set<Id> memberIds = new Set<Id>();
        for (Contact c : members) {
            memberIds.add(c.Id);
        }

        Map<Id, Monthly_Attendance__c> attendanceByMember = new Map<Id, Monthly_Attendance__c>();
        for (Monthly_Attendance__c att : [
            SELECT Member__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Month_Year__c = :monthYear
              AND Member__c IN :memberIds
            WITH USER_MODE
        ]) {
            attendanceByMember.put(att.Member__c, att);
        }

        for (Contact c : members) {
            MemberAttendanceRow row = new MemberAttendanceRow();
            row.memberName = c.Name;
            Monthly_Attendance__c att = attendanceByMember.get(c.Id);
            row.dailyStatusMap = att != null
                ? parseDailyStatuses(att.Daily_Log_JSON__c)
                : new Map<String, String>();
            result.rows.add(row);
        }

        return result;
    }

    /**
     * @description Returns Payment__c rows for the specified calendar year and month with DUE / DUE PAID status.
     */
    @AuraEnabled
    public static List<CashCollectionRow> getCashCollectionExport(Integer year, Integer month) {
        if (year == null || month == null || month < 1 || month > 12) {
            throw createAuraException('A valid year and month (1-12) are required for Cash Collection export.');
        }

        List<Payment__c> payments = [
            SELECT Id, Payment_Date__c, Amount__c, Mode_of_Payment__c,
                   Member__r.Name,
                   Membership__c, Membership__r.Package__c, Membership__r.Membership_Type__c,
                   Membership__r.End_Date__c, Membership__r.Balance_Due__c
            FROM Payment__c
            WHERE CALENDAR_YEAR(Payment_Date__c) = :year
              AND CALENDAR_MONTH(Payment_Date__c) = :month
            WITH USER_MODE
            ORDER BY Payment_Date__c ASC, CreatedDate ASC
        ];

        List<CashCollectionRow> rows = new List<CashCollectionRow>();
        if (payments.isEmpty()) {
            return rows;
        }

        Set<Id> membershipIds = new Set<Id>();
        for (Payment__c p : payments) {
            if (p.Membership__c != null) {
                membershipIds.add(p.Membership__c);
            }
        }

        Map<Id, Integer> paymentCountByMembership = new Map<Id, Integer>();
        if (!membershipIds.isEmpty()) {
            for (AggregateResult ar : [
                SELECT Membership__c membershipId, COUNT(Id) payCount
                FROM Payment__c
                WHERE Membership__c IN :membershipIds
                WITH USER_MODE
                GROUP BY Membership__c
            ]) {
                paymentCountByMembership.put(
                    (Id) ar.get('membershipId'),
                    Integer.valueOf(ar.get('payCount'))
                );
            }
        }

        for (Payment__c p : payments) {
            CashCollectionRow row = new CashCollectionRow();
            row.paymentDate = p.Payment_Date__c;
            row.memberName = p.Member__r != null ? p.Member__r.Name : '';
            row.amount = p.Amount__c;
            row.modeOfPayment = p.Mode_of_Payment__c;
            row.packageName = p.Membership__r != null ? p.Membership__r.Package__c : '';
            row.remark = p.Membership__r != null ? p.Membership__r.Membership_Type__c : '';
            row.dueDate = p.Membership__r != null ? p.Membership__r.End_Date__c : null;

            Decimal balanceDue = (p.Membership__r != null && p.Membership__r.Balance_Due__c != null)
                ? p.Membership__r.Balance_Due__c
                : 0;
            Integer totalPayments = paymentCountByMembership.containsKey(p.Membership__c)
                ? paymentCountByMembership.get(p.Membership__c)
                : 1;

            if (balanceDue > 0) {
                row.dueStatus = balanceDue.stripTrailingZeros().toPlainString() + ' DUE';
            } else if (balanceDue == 0 && totalPayments > 1) {
                row.dueStatus = 'DUE PAID';
            } else {
                row.dueStatus = '';
            }
            rows.add(row);
        }

        return rows;
    }

    /**
     * @description Returns Member Contact details for the 18-column Client Details export.
     */
    @AuraEnabled
    public static List<ClientDetailsRow> getClientDetailsExport(Boolean includeExpired) {
        Boolean includeExp = includeExpired != null ? includeExpired : true;

        String query = 'SELECT Name, Gender__c, Birthdate, Phone, '
            + 'MailingStreet, MailingCity, MailingState, MailingPostalCode, '
            + 'Date_of_Joining__c, Membership_End_Date__c, Payment_Status__c, '
            + 'CreatedBy.Name, CreatedDate, Membership_Remarks__c, Description, '
            + 'Assigned_Trainer__r.Name, Referred_By__r.Name, External_Referral_Name__c, '
            + 'Emergency_Contact_Name__c, Emergency_Relation__c, Emergency_Phone__c, Emergency_Email__c '
            + 'FROM Contact '
            + 'WHERE RecordType.DeveloperName = \'Member\' ';

        if (!includeExp) {
            query += 'AND Payment_Status__c != \'Expired\' ';
        }
        query += 'WITH USER_MODE ORDER BY Name ASC';

        List<Contact> members = Database.query(query);
        List<ClientDetailsRow> rows = new List<ClientDetailsRow>();

        for (Contact c : members) {
            ClientDetailsRow row = new ClientDetailsRow();
            row.memberName = c.Name;
            row.gender = c.Gender__c;
            row.dob = c.Birthdate;
            row.phone = c.Phone;
            row.address = formatAddress(c);
            row.doj = c.Date_of_Joining__c;
            row.endMembership = c.Membership_End_Date__c;
            row.paymentStatus = c.Payment_Status__c;
            row.addedBy = c.CreatedBy != null ? c.CreatedBy.Name : '';
            row.addedDate = c.CreatedDate != null ? c.CreatedDate.date() : null;
            row.statusRemarks = c.Membership_Remarks__c;
            row.memberNote = c.Description;
            row.trainerName = c.Assigned_Trainer__r != null ? c.Assigned_Trainer__r.Name : '';
            row.referenceName = (c.Referred_By__r != null && String.isNotBlank(c.Referred_By__r.Name))
                ? c.Referred_By__r.Name
                : c.External_Referral_Name__c;
            row.contactPersonName = c.Emergency_Contact_Name__c;
            row.relation = c.Emergency_Relation__c;
            row.contactPersonNumber = c.Emergency_Phone__c;
            row.contactPersonEmail = c.Emergency_Email__c;
            rows.add(row);
        }

        return rows;
    }

    /**
     * @description Returns chronologically ordered month tabs of Cash Collection payments for a date range.
     *              Skips months with zero payments; returns empty list if no payments exist in range.
     */
    @AuraEnabled
    public static List<MonthSheetWrapper> getCashCollectionRangeData(
        Integer startYear,
        Integer startMonth,
        Integer endYear,
        Integer endMonth
    ) {
        validateMonthRange(startYear, startMonth, endYear, endMonth);

        Date startDate = Date.newInstance(startYear, startMonth, 1);
        Date endDate = Date.newInstance(endYear, endMonth, Date.daysInMonth(endYear, endMonth));

        List<Payment__c> payments = [
            SELECT Id, Payment_Date__c, Amount__c, Mode_of_Payment__c,
                   Member__r.Name,
                   Membership__c, Membership__r.Package__c, Membership__r.Membership_Type__c,
                   Membership__r.End_Date__c, Membership__r.Balance_Due__c
            FROM Payment__c
            WHERE Payment_Date__c >= :startDate
              AND Payment_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Payment_Date__c ASC, CreatedDate ASC
        ];

        List<MonthSheetWrapper> sheets = new List<MonthSheetWrapper>();
        if (payments.isEmpty()) {
            return sheets;
        }

        Map<Id, Integer> paymentCountByMembership = getPaymentCountsByMembership(payments);
        Map<String, List<CashCollectionRow>> rowsByMonthKey = new Map<String, List<CashCollectionRow>>();
        for (Payment__c p : payments) {
            String key = formatMonthKey(p.Payment_Date__c.year(), p.Payment_Date__c.month());
            if (!rowsByMonthKey.containsKey(key)) {
                rowsByMonthKey.put(key, new List<CashCollectionRow>());
            }
            rowsByMonthKey.get(key).add(mapPaymentToRow(p, paymentCountByMembership));
        }

        for (String monthKey : buildMonthKeys(startYear, startMonth, endYear, endMonth)) {
            if (!rowsByMonthKey.containsKey(monthKey)) {
                continue;
            }
            Integer yr = Integer.valueOf(monthKey.substring(0, 4));
            Integer mo = Integer.valueOf(monthKey.substring(5, 7));
            MonthSheetWrapper sheet = new MonthSheetWrapper();
            sheet.tabName = formatTabName(yr, mo);
            sheet.year = yr;
            sheet.month = mo;
            sheet.rows = rowsByMonthKey.get(monthKey);
            sheets.add(sheet);
        }

        return sheets;
    }

    /**
     * @description Returns chronologically ordered month tabs of Monthly Attendance for a date range.
     *              In multi-month mode, skips months with zero Monthly_Attendance__c records.
     */
    @AuraEnabled
    public static List<AttendanceSheetWrapper> getAttendanceRangeData(
        Integer startYear,
        Integer startMonth,
        Integer endYear,
        Integer endMonth
    ) {
        validateMonthRange(startYear, startMonth, endYear, endMonth);

        List<String> monthKeys = buildMonthKeys(startYear, startMonth, endYear, endMonth);
        Boolean isSingleMonth = monthKeys.size() == 1;

        List<Monthly_Attendance__c> attendanceRecords = [
            SELECT Member__c, Member__r.Name, Month_Year__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Month_Year__c IN :monthKeys
            WITH USER_MODE
        ];

        List<Contact> activeMembers = [
            SELECT Id, Name
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Payment_Status__c IN ('Active', 'Due')
            WITH USER_MODE
            ORDER BY Name ASC
        ];

        Map<String, Map<Id, Monthly_Attendance__c>> attByMonthAndMember =
            new Map<String, Map<Id, Monthly_Attendance__c>>();
        Map<Id, String> memberNamesById = new Map<Id, String>();

        for (Contact c : activeMembers) {
            memberNamesById.put(c.Id, c.Name);
        }

        for (Monthly_Attendance__c att : attendanceRecords) {
            if (!attByMonthAndMember.containsKey(att.Month_Year__c)) {
                attByMonthAndMember.put(att.Month_Year__c, new Map<Id, Monthly_Attendance__c>());
            }
            attByMonthAndMember.get(att.Month_Year__c).put(att.Member__c, att);
            if (!memberNamesById.containsKey(att.Member__c) && att.Member__r != null) {
                memberNamesById.put(att.Member__c, att.Member__r.Name);
            }
        }

        List<AttendanceSheetWrapper> sheets = new List<AttendanceSheetWrapper>();
        if (isSingleMonth && activeMembers.isEmpty() && attendanceRecords.isEmpty()) {
            return sheets;
        }
        if (!isSingleMonth && attendanceRecords.isEmpty()) {
            return sheets;
        }

        for (String monthKey : monthKeys) {
            Map<Id, Monthly_Attendance__c> monthMap = attByMonthAndMember.get(monthKey);
            if (!isSingleMonth && (monthMap == null || monthMap.isEmpty())) {
                continue;
            }

            Integer yr = Integer.valueOf(monthKey.substring(0, 4));
            Integer mo = Integer.valueOf(monthKey.substring(5, 7));

            AttendanceSheetWrapper sheet = new AttendanceSheetWrapper();
            sheet.tabName = formatTabName(yr, mo);
            sheet.year = yr;
            sheet.month = mo;
            sheet.daysInMonth = Date.daysInMonth(yr, mo);
            sheet.rows = new List<MemberAttendanceRow>();

            Set<Id> includedIds = new Set<Id>();
            for (Contact c : activeMembers) {
                includedIds.add(c.Id);
                Monthly_Attendance__c att = monthMap != null ? monthMap.get(c.Id) : null;
                MemberAttendanceRow row = new MemberAttendanceRow();
                row.memberName = c.Name;
                row.dailyStatusMap = att != null
                    ? parseDailyStatuses(att.Daily_Log_JSON__c)
                    : new Map<String, String>();
                sheet.rows.add(row);
            }

            if (monthMap != null) {
                for (Id mId : monthMap.keySet()) {
                    if (!includedIds.contains(mId)) {
                        Monthly_Attendance__c att = monthMap.get(mId);
                        MemberAttendanceRow row = new MemberAttendanceRow();
                        row.memberName = memberNamesById.get(mId);
                        row.dailyStatusMap = parseDailyStatuses(att.Daily_Log_JSON__c);
                        sheet.rows.add(row);
                    }
                }
            }

            sheets.add(sheet);
        }

        return sheets;
    }

    private static void validateMonthRange(
        Integer startYear,
        Integer startMonth,
        Integer endYear,
        Integer endMonth
    ) {
        if (startYear == null || startMonth == null || endYear == null || endMonth == null
            || startMonth < 1 || startMonth > 12 || endMonth < 1 || endMonth > 12) {
            throw createAuraException('Valid start and end year/month (1-12) are required.');
        }
        if (startYear > endYear || (startYear == endYear && startMonth > endMonth)) {
            throw createAuraException('Start month/year cannot be after end month/year.');
        }
    }

    private static List<String> buildMonthKeys(
        Integer startYear,
        Integer startMonth,
        Integer endYear,
        Integer endMonth
    ) {
        List<String> keys = new List<String>();
        Integer curY = startYear;
        Integer curM = startMonth;
        while (curY < endYear || (curY == endYear && curM <= endMonth)) {
            keys.add(formatMonthKey(curY, curM));
            curM++;
            if (curM > 12) {
                curM = 1;
                curY++;
            }
        }
        return keys;
    }

    private static String formatMonthKey(Integer year, Integer month) {
        String monthStr = month < 10 ? '0' + month : String.valueOf(month);
        return String.valueOf(year) + '-' + monthStr;
    }

    private static String formatTabName(Integer year, Integer month) {
        return MONTH_ABBRS[month - 1] + ' ' + String.valueOf(year);
    }

    private static Map<Id, Integer> getPaymentCountsByMembership(List<Payment__c> payments) {
        Set<Id> membershipIds = new Set<Id>();
        for (Payment__c p : payments) {
            if (p.Membership__c != null) {
                membershipIds.add(p.Membership__c);
            }
        }
        Map<Id, Integer> paymentCountByMembership = new Map<Id, Integer>();
        if (!membershipIds.isEmpty()) {
            for (AggregateResult ar : [
                SELECT Membership__c membershipId, COUNT(Id) payCount
                FROM Payment__c
                WHERE Membership__c IN :membershipIds
                WITH USER_MODE
                GROUP BY Membership__c
            ]) {
                paymentCountByMembership.put(
                    (Id) ar.get('membershipId'),
                    Integer.valueOf(ar.get('payCount'))
                );
            }
        }
        return paymentCountByMembership;
    }

    private static CashCollectionRow mapPaymentToRow(
        Payment__c p,
        Map<Id, Integer> paymentCountByMembership
    ) {
        CashCollectionRow row = new CashCollectionRow();
        row.paymentDate = p.Payment_Date__c;
        row.memberName = p.Member__r != null ? p.Member__r.Name : '';
        row.amount = p.Amount__c;
        row.modeOfPayment = p.Mode_of_Payment__c;
        row.packageName = p.Membership__r != null ? p.Membership__r.Package__c : '';
        row.remark = p.Membership__r != null ? p.Membership__r.Membership_Type__c : '';
        row.dueDate = p.Membership__r != null ? p.Membership__r.End_Date__c : null;

        Decimal balanceDue = (p.Membership__r != null && p.Membership__r.Balance_Due__c != null)
            ? p.Membership__r.Balance_Due__c
            : 0;
        Integer totalPayments = paymentCountByMembership.containsKey(p.Membership__c)
            ? paymentCountByMembership.get(p.Membership__c)
            : 1;

        if (balanceDue > 0) {
            row.dueStatus = balanceDue.stripTrailingZeros().toPlainString() + ' DUE';
        } else if (balanceDue == 0 && totalPayments > 1) {
            row.dueStatus = 'DUE PAID';
        } else {
            row.dueStatus = '';
        }
        return row;
    }

    private static Map<String, String> parseDailyStatuses(String rawJson) {
        Map<String, String> parsed = new Map<String, String>();
        if (String.isBlank(rawJson)) {
            return parsed;
        }
        Map<String, Object> rawMap = (Map<String, Object>) JSON.deserializeUntyped(rawJson);
        for (String dayKey : rawMap.keySet()) {
            Object val = rawMap.get(dayKey);
            if (val instanceof String) {
                parsed.put(dayKey, (String) val);
            } else if (val instanceof Map<String, Object>) {
                Map<String, Object> obj = (Map<String, Object>) val;
                if (obj.containsKey('status') && obj.get('status') != null) {
                    parsed.put(dayKey, String.valueOf(obj.get('status')));
                } else if (obj.containsKey('s') && obj.get('s') != null) {
                    parsed.put(dayKey, String.valueOf(obj.get('s')));
                }
            }
        }
        return parsed;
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
        return String.join(parts, ', ');
    }

    private static AuraHandledException createAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
