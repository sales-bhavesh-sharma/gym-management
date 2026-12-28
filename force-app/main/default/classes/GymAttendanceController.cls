/**
 * @description LWC Controller for Front-Desk Check-In, Check-Out, Undo, Gym Holiday marking,
 *              and Monthly CSV Export using compact Daily_Log_JSON__c storage.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.AvoidBooleanMethodParameters, PMD.AvoidDeeplyNestedIfStmts, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.NcssCount, PMD.NcssMethodCount, PMD.StdCyclomaticComplexity')
public with sharing class GymAttendanceController {

    /**
     * @description Response wrapper containing holiday flag and active/due member attendance rows.
     */
    public class DailyAttendanceResponse {
        @AuraEnabled public Boolean isHoliday;
        @AuraEnabled public List<MemberAttendanceWrapper> members;
    }

    /**
     * @description Wrapper DTO for each member's attendance status and Check-In/Out timestamps.
     */
    public class MemberAttendanceWrapper {
        @AuraEnabled public Id memberId;
        @AuraEnabled public String memberName;
        @AuraEnabled public String phone;
        @AuraEnabled public String paymentStatus;
        @AuraEnabled public Decimal pendingDue;
        @AuraEnabled public String status;
        @AuraEnabled public String checkInTime;
        @AuraEnabled public String checkOutTime;
        @AuraEnabled public Id attendanceRecordId;
    }

    /**
     * @description Returns holiday state and attendance status for all Active/Due members on the selected date.
     */
    @AuraEnabled(cacheable=true)
    public static DailyAttendanceResponse getDailyAttendance(Date selectedDate) {
        Date targetDate = selectedDate != null ? selectedDate : Date.today();
        String monthYear = formatMonthYear(targetDate);
        String dayKey = String.valueOf(targetDate.day());

        List<Contact> members = [
            SELECT Id, Name, Phone, Payment_Status__c, Total_Pending_Due__c
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Payment_Status__c IN ('Active', 'Due')
            WITH USER_MODE
            ORDER BY Name ASC
        ];

        DailyAttendanceResponse response = new DailyAttendanceResponse();
        response.isHoliday = false;
        response.members = new List<MemberAttendanceWrapper>();

        if (members.isEmpty()) {
            return response;
        }

        Set<Id> memberIds = new Set<Id>();
        for (Contact c : members) {
            memberIds.add(c.Id);
        }

        Map<Id, Monthly_Attendance__c> attendanceByMember = new Map<Id, Monthly_Attendance__c>();
        for (Monthly_Attendance__c att : [
            SELECT Id, Member__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Month_Year__c = :monthYear
              AND Member__c IN :memberIds
            WITH USER_MODE
        ]) {
            attendanceByMember.put(att.Member__c, att);
        }

        Integer holidayCount = 0;
        for (Contact c : members) {
            MemberAttendanceWrapper row = new MemberAttendanceWrapper();
            row.memberId = c.Id;
            row.memberName = c.Name;
            row.phone = c.Phone;
            row.paymentStatus = c.Payment_Status__c;
            row.pendingDue = c.Total_Pending_Due__c != null ? c.Total_Pending_Due__c : 0;
            row.status = '';
            row.checkInTime = '';
            row.checkOutTime = '';

            Monthly_Attendance__c att = attendanceByMember.get(c.Id);
            if (att != null) {
                row.attendanceRecordId = att.Id;
                Map<String, Map<String, String>> logMap = parseDayLogs(att.Daily_Log_JSON__c);
                if (logMap.containsKey(dayKey)) {
                    Map<String, String> dayEntry = logMap.get(dayKey);
                    row.status = dayEntry.containsKey('status') ? dayEntry.get('status') : '';
                    row.checkInTime = dayEntry.containsKey('in') ? dayEntry.get('in') : '';
                    row.checkOutTime = dayEntry.containsKey('out') ? dayEntry.get('out') : '';
                    if (row.status == 'H') {
                        holidayCount++;
                    }
                }
            }
            response.members.add(row);
        }

        if (holidayCount > 0) {
            response.isHoliday = true;
        }
        return response;
    }

    /**
     * @description Checks in a member for the targetDate with status 'P' and checkInTime, updating Total_Present_Days__c.
     */
    @AuraEnabled
    public static MemberAttendanceWrapper checkInMember(Id contactId, Date targetDate, String checkInTime) {
        if (contactId == null || targetDate == null) {
            throw createAuraException('Contact ID and Target Date are required for Check-In.');
        }

        String timeStr = String.isNotBlank(checkInTime) ? checkInTime.trim() : Datetime.now().format('hh:mm a');
        String monthYear = formatMonthYear(targetDate);
        String dayKey = String.valueOf(targetDate.day());
        String uniqueKey = String.valueOf(contactId) + '_' + monthYear;

        Monthly_Attendance__c record = getOrInitAttendanceRecord(contactId, monthYear, uniqueKey);
        Map<String, Map<String, String>> logMap = parseDayLogs(record.Daily_Log_JSON__c);

        Map<String, String> entry = logMap.containsKey(dayKey) ? logMap.get(dayKey) : new Map<String, String>();
        entry.put('status', 'P');
        entry.put('in', timeStr);
        logMap.put(dayKey, entry);

        recalculateAndSave(record, logMap);

        MemberAttendanceWrapper res = new MemberAttendanceWrapper();
        res.memberId = contactId;
        res.status = 'P';
        res.checkInTime = timeStr;
        res.checkOutTime = entry.containsKey('out') ? entry.get('out') : '';
        res.attendanceRecordId = record.Id;
        return res;
    }

    /**
     * @description Records check-out time on an existing checked-in member's daily log entry.
     */
    @AuraEnabled
    public static MemberAttendanceWrapper checkOutMember(Id contactId, Date targetDate, String checkOutTime) {
        if (contactId == null || targetDate == null) {
            throw createAuraException('Contact ID and Target Date are required for Check-Out.');
        }

        String timeStr = String.isNotBlank(checkOutTime) ? checkOutTime.trim() : Datetime.now().format('hh:mm a');
        String monthYear = formatMonthYear(targetDate);
        String dayKey = String.valueOf(targetDate.day());
        String uniqueKey = String.valueOf(contactId) + '_' + monthYear;

        List<Monthly_Attendance__c> existing = [
            SELECT Id, Member__c, Month_Year__c, Unique_Member_Month__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Unique_Member_Month__c = :uniqueKey
            WITH USER_MODE
            LIMIT 1
        ];
        if (existing.isEmpty()) {
            throw createAuraException('Member is not checked in for the selected date.');
        }

        Monthly_Attendance__c record = existing[0];
        Map<String, Map<String, String>> logMap = parseDayLogs(record.Daily_Log_JSON__c);
        if (!logMap.containsKey(dayKey) || logMap.get(dayKey).get('status') != 'P') {
            throw createAuraException('Member must be checked in before checking out.');
        }

        Map<String, String> entry = logMap.get(dayKey);
        entry.put('out', timeStr);
        logMap.put(dayKey, entry);

        recalculateAndSave(record, logMap);

        MemberAttendanceWrapper res = new MemberAttendanceWrapper();
        res.memberId = contactId;
        res.status = 'P';
        res.checkInTime = entry.containsKey('in') ? entry.get('in') : '';
        res.checkOutTime = timeStr;
        res.attendanceRecordId = record.Id;
        return res;
    }

    /**
     * @description Removes a member's check-in entry for targetDate and recalculates Total_Present_Days__c.
     */
    @AuraEnabled
    public static void undoCheckIn(Id contactId, Date targetDate) {
        if (contactId == null || targetDate == null) {
            throw createAuraException('Contact ID and Target Date are required to undo check-in.');
        }

        String monthYear = formatMonthYear(targetDate);
        String dayKey = String.valueOf(targetDate.day());
        String uniqueKey = String.valueOf(contactId) + '_' + monthYear;

        List<Monthly_Attendance__c> existing = [
            SELECT Id, Member__c, Month_Year__c, Unique_Member_Month__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Unique_Member_Month__c = :uniqueKey
            WITH USER_MODE
            LIMIT 1
        ];
        if (existing.isEmpty()) {
            return;
        }

        Monthly_Attendance__c record = existing[0];
        Map<String, Map<String, String>> logMap = parseDayLogs(record.Daily_Log_JSON__c);
        if (logMap.containsKey(dayKey)) {
            logMap.remove(dayKey);
            recalculateAndSave(record, logMap);
        }
    }

    /**
     * @description Bulk-upserts Monthly_Attendance__c for all active/due Member Contacts, marking or unmarking targetDate as Holiday ('H').
     */
    @AuraEnabled
    public static void markDateAsHoliday(Date targetDate, Boolean isHoliday) {
        if (targetDate == null) {
            throw createAuraException('Target Date is required to update Holiday status.');
        }

        Boolean markHoliday = isHoliday != null ? isHoliday : true;
        String monthYear = formatMonthYear(targetDate);
        String dayKey = String.valueOf(targetDate.day());

        List<Contact> activeMembers = [
            SELECT Id
            FROM Contact
            WHERE RecordType.DeveloperName = 'Member'
              AND Payment_Status__c IN ('Active', 'Due')
            WITH USER_MODE
        ];
        if (activeMembers.isEmpty()) {
            return;
        }

        Set<Id> memberIds = new Set<Id>();
        for (Contact c : activeMembers) {
            memberIds.add(c.Id);
        }

        Map<Id, Monthly_Attendance__c> existingByMember = new Map<Id, Monthly_Attendance__c>();
        for (Monthly_Attendance__c att : [
            SELECT Id, Member__c, Month_Year__c, Unique_Member_Month__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Month_Year__c = :monthYear
              AND Member__c IN :memberIds
            WITH USER_MODE
        ]) {
            existingByMember.put(att.Member__c, att);
        }

        List<Monthly_Attendance__c> toUpsert = new List<Monthly_Attendance__c>();
        for (Contact c : activeMembers) {
            String uniqueKey = String.valueOf(c.Id) + '_' + monthYear;
            Monthly_Attendance__c record = existingByMember.containsKey(c.Id)
                ? existingByMember.get(c.Id)
                : new Monthly_Attendance__c(
                    Member__c = c.Id,
                    Month_Year__c = monthYear,
                    Unique_Member_Month__c = uniqueKey
                );

            Map<String, Map<String, String>> logMap = parseDayLogs(record.Daily_Log_JSON__c);
            if (markHoliday) {
                logMap.put(dayKey, new Map<String, String>{ 'status' => 'H' });
            } else if (logMap.containsKey(dayKey) && logMap.get(dayKey).get('status') == 'H') {
                logMap.remove(dayKey);
            } else if (!existingByMember.containsKey(c.Id)) {
                continue;
            }

            applyCountsAndSerialize(record, logMap);
            toUpsert.add(record);
        }

        if (!toUpsert.isEmpty()) {
            Database.upsert(toUpsert, Monthly_Attendance__c.Unique_Member_Month__c, AccessLevel.USER_MODE);
        }
    }

    /**
     * @description Returns all Monthly_Attendance__c records for the given YYYY-MM month for CSV export.
     */
    @AuraEnabled(cacheable=true)
    public static List<Monthly_Attendance__c> getMonthlyMatrixForExport(String monthYear) {
        String targetMonth = String.isNotBlank(monthYear) ? monthYear.trim() : formatMonthYear(Date.today());
        return [
            SELECT Id, Member__r.Name, Member__r.Phone, Daily_Log_JSON__c,
                   Total_Present_Days__c, Total_Absent_Days__c, Total_Holiday_Days__c
            FROM Monthly_Attendance__c
            WHERE Month_Year__c = :targetMonth
            WITH USER_MODE
            ORDER BY Member__r.Name ASC
        ];
    }

    private static Monthly_Attendance__c getOrInitAttendanceRecord(Id contactId, String monthYear, String uniqueKey) {
        List<Monthly_Attendance__c> existing = [
            SELECT Id, Member__c, Month_Year__c, Unique_Member_Month__c, Daily_Log_JSON__c
            FROM Monthly_Attendance__c
            WHERE Unique_Member_Month__c = :uniqueKey
            WITH USER_MODE
            LIMIT 1
        ];
        return existing.isEmpty()
            ? new Monthly_Attendance__c(
                Member__c = contactId,
                Month_Year__c = monthYear,
                Unique_Member_Month__c = uniqueKey
            )
            : existing[0];
    }

    private static void recalculateAndSave(Monthly_Attendance__c record, Map<String, Map<String, String>> logMap) {
        applyCountsAndSerialize(record, logMap);
        Database.upsert(record, Monthly_Attendance__c.Unique_Member_Month__c, AccessLevel.USER_MODE);
    }

    private static void applyCountsAndSerialize(Monthly_Attendance__c record, Map<String, Map<String, String>> logMap) {
        Integer presentCount = 0;
        Integer absentCount = 0;
        Integer holidayCount = 0;
        for (Map<String, String> entry : logMap.values()) {
            String dayStatus = entry.get('status');
            if (dayStatus == 'P') {
                presentCount++;
            } else if (dayStatus == 'A') {
                absentCount++;
            } else if (dayStatus == 'H') {
                holidayCount++;
            }
        }
        record.Daily_Log_JSON__c = JSON.serialize(logMap);
        record.Total_Present_Days__c = presentCount;
        record.Total_Absent_Days__c = absentCount;
        record.Total_Holiday_Days__c = holidayCount;
    }

    private static String formatMonthYear(Date d) {
        String monthStr = d.month() < 10 ? '0' + String.valueOf(d.month()) : String.valueOf(d.month());
        return String.valueOf(d.year()) + '-' + monthStr;
    }

    private static Map<String, Map<String, String>> parseDayLogs(String rawJson) {
        Map<String, Map<String, String>> result = new Map<String, Map<String, String>>();
        if (String.isBlank(rawJson)) {
            return result;
        }
        Map<String, Object> untyped = (Map<String, Object>) JSON.deserializeUntyped(rawJson);
        for (String dayKey : untyped.keySet()) {
            Object val = untyped.get(dayKey);
            if (val == null) {
                continue;
            }
            if (val instanceof String) {
                result.put(dayKey, new Map<String, String>{ 'status' => String.valueOf(val) });
            } else if (val instanceof Map<String, Object>) {
                Map<String, Object> rawEntry = (Map<String, Object>) val;
                Map<String, String> entry = new Map<String, String>();
                // Support both 'status' and legacy 's' key
                if (rawEntry.get('status') != null) {
                    entry.put('status', String.valueOf(rawEntry.get('status')));
                } else if (rawEntry.get('s') != null) {
                    entry.put('status', String.valueOf(rawEntry.get('s')));
                }
                if (rawEntry.get('in') != null) {
                    entry.put('in', String.valueOf(rawEntry.get('in')));
                }
                if (rawEntry.get('out') != null) {
                    entry.put('out', String.valueOf(rawEntry.get('out')));
                }
                result.put(dayKey, entry);
            }
        }
        return result;
    }

    private static AuraHandledException createAuraException(String msg) {
        AuraHandledException ex = new AuraHandledException(msg);
        ex.setMessage(msg);
        return ex;
    }
}
