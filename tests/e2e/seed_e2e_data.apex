// Idempotent E2E seed script for gym-pmd-scratch
List<Account> accs = [SELECT Id FROM Account WHERE Name = 'Body Zone' LIMIT 1];
Account acc;
if (accs.isEmpty()) {
    acc = new Account(Name = 'Body Zone');
    insert acc;
} else {
    acc = accs[0];
}

Map<String, Id> rtMap = new Map<String, Id>();
for (RecordType rt : [
    SELECT Id, DeveloperName FROM RecordType
    WHERE SObjectType = 'Contact' AND DeveloperName IN ('Member', 'Trainer')
]) {
    rtMap.put(rt.DeveloperName, rt.Id);
}

// Clean up any previous positive registration E2E test member
List<Contact> prevE2e = [SELECT Id FROM Contact WHERE Phone = '9876501234'];
if (!prevE2e.isEmpty()) {
    delete prevE2e;
}

// Ensure Trainer exists
List<Contact> trainers = [SELECT Id FROM Contact WHERE Phone = '9811112222' LIMIT 1];
Contact trainer = trainers.isEmpty()
    ? new Contact(FirstName = 'Vikram', LastName = 'Trainer', Phone = '9811112222', AccountId = acc.Id, RecordTypeId = rtMap.get('Trainer'))
    : trainers[0];
if (trainer.Id == null) {
    insert trainer;
}

// Ensure Kabir Mehta (dedicated due member for Collect Payment E2E test)
List<Contact> existingKabir = [SELECT Id FROM Contact WHERE Phone = '9844445555' LIMIT 1];
if (!existingKabir.isEmpty()) {
    delete existingKabir;
}
Contact kabir = new Contact(
    FirstName = 'Kabir',
    LastName = 'Mehta',
    Phone = '9844445555',
    Email = 'kabir.mehta@example.com',
    Gender__c = 'Male',
    Date_of_Joining__c = Date.today(),
    Assigned_Trainer__c = trainer.Id,
    AccountId = acc.Id,
    RecordTypeId = rtMap.get('Member')
);
insert kabir;

Membership__c km = new Membership__c(
    Member__c = kabir.Id,
    Package__c = '3 Month',
    Status__c = 'Active',
    Start_Date__c = Date.today(),
    End_Date__c = Date.today().addDays(90),
    Plan_Amount__c = 4500,
    Is_Registration_Membership__c = true
);
insert km;

Payment__c kp = new Payment__c(
    Membership__c = km.Id,
    Member__c = kabir.Id,
    Amount__c = 2500,
    Mode_of_Payment__c = 'PhonePe',
    Payment_Date__c = Date.today()
);
insert kp;

// Ensure Monthly Attendance log exists for current month so Monthly Attendance Excel export always has data
Date today = Date.today();
String monthYear = String.valueOf(today.year()) + '-' + (today.month() < 10 ? '0' : '') + String.valueOf(today.month());
List<Contact> aaravs = [SELECT Id FROM Contact WHERE Phone = '9822223333' LIMIT 1];
if (!aaravs.isEmpty()) {
    String uKey = aaravs[0].Id + '_' + monthYear;
    List<Monthly_Attendance__c> existingAtt = [SELECT Id FROM Monthly_Attendance__c WHERE Unique_Member_Month__c = :uKey LIMIT 1];
    if (existingAtt.isEmpty()) {
        insert new Monthly_Attendance__c(
            Member__c = aaravs[0].Id,
            Month_Year__c = monthYear,
            Unique_Member_Month__c = uKey,
            Daily_Log_JSON__c = '{"1":{"status":"P","in":"07:00 AM","out":"08:15 AM"},"2":{"status":"P","in":"07:10 AM","out":"08:20 AM"}}',
            Total_Present_Days__c = 2,
            Total_Absent_Days__c = 0,
            Total_Holiday_Days__c = 0
        );
    }
}

System.debug('E2E_SEED_DONE: Kabir=' + kabir.Id);
