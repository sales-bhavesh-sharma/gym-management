// Fully self-contained, idempotent E2E seed script for any fresh scratch org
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

// Clean up any previous E2E test contacts so runs are 100% repeatable
List<Contact> prevE2e = [
    SELECT Id FROM Contact WHERE Phone IN ('9876501234', '9822223333', '9833334444', '9844445555')
];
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

// 1. Aarav Patel (Active, Paid, 3 Month registration plan + Health Assessment + Monthly Attendance)
Contact aarav = new Contact(
    FirstName = 'Aarav',
    LastName = 'Patel',
    Phone = '9822223333',
    Email = 'aarav.patel@example.com',
    Gender__c = 'Male',
    Date_of_Joining__c = Date.today(),
    Assigned_Trainer__c = trainer.Id,
    AccountId = acc.Id,
    RecordTypeId = rtMap.get('Member')
);

// 2. Riya Verma (Active, Due ₹1,000, 1 Month plan)
Contact riya = new Contact(
    FirstName = 'Riya',
    LastName = 'Verma',
    Phone = '9833334444',
    Email = 'riya.verma@example.com',
    Gender__c = 'Female',
    Date_of_Joining__c = Date.today(),
    Assigned_Trainer__c = trainer.Id,
    AccountId = acc.Id,
    RecordTypeId = rtMap.get('Member')
);

// 3. Kabir Mehta (Active, Due ₹2,000, 3 Month plan — dedicated for Collect Payment E2E test)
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
insert new List<Contact>{ aarav, riya, kabir };

Membership__c am = new Membership__c(
    Member__c = aarav.Id,
    Package__c = '3 Month',
    Status__c = 'Active',
    Start_Date__c = Date.today(),
    End_Date__c = Date.today().addDays(90),
    Plan_Amount__c = 4500,
    Is_Registration_Membership__c = true
);
Membership__c rm = new Membership__c(
    Member__c = riya.Id,
    Package__c = '1 Month',
    Status__c = 'Active',
    Start_Date__c = Date.today(),
    End_Date__c = Date.today().addDays(30),
    Plan_Amount__c = 2000,
    Is_Registration_Membership__c = true
);
Membership__c km = new Membership__c(
    Member__c = kabir.Id,
    Package__c = '3 Month',
    Status__c = 'Active',
    Start_Date__c = Date.today(),
    End_Date__c = Date.today().addDays(90),
    Plan_Amount__c = 4500,
    Is_Registration_Membership__c = true
);
insert new List<Membership__c>{ am, rm, km };

Payment__c ap = new Payment__c(
    Membership__c = am.Id,
    Member__c = aarav.Id,
    Amount__c = 4500,
    Mode_of_Payment__c = 'UPI',
    Payment_Date__c = Date.today()
);
Payment__c rp = new Payment__c(
    Membership__c = rm.Id,
    Member__c = riya.Id,
    Amount__c = 1000,
    Mode_of_Payment__c = 'Cash',
    Payment_Date__c = Date.today()
);
Payment__c kp = new Payment__c(
    Membership__c = km.Id,
    Member__c = kabir.Id,
    Amount__c = 2500,
    Mode_of_Payment__c = 'PhonePe',
    Payment_Date__c = Date.today()
);
insert new List<Payment__c>{ ap, rp, kp };

insert new Health_Assessment__c(
    Member__c = aarav.Id,
    Assessment_Date__c = Date.today(),
    Height_cm__c = 175,
    Weight_kg__c = 72
);

// Seed current-month Monthly Attendance log so Monthly Attendance Excel export always has data
Date today = Date.today();
String monthYear = String.valueOf(today.year()) + '-' + (today.month() < 10 ? '0' : '') + String.valueOf(today.month());
String uKey = aarav.Id + '_' + monthYear;
insert new Monthly_Attendance__c(
    Member__c = aarav.Id,
    Month_Year__c = monthYear,
    Unique_Member_Month__c = uKey,
    Daily_Log_JSON__c = '{"1":{"status":"P","in":"07:00 AM","out":"08:15 AM"},"2":{"status":"P","in":"07:10 AM","out":"08:20 AM"}}',
    Total_Present_Days__c = 2,
    Total_Absent_Days__c = 0,
    Total_Holiday_Days__c = 0
);

System.debug('E2E_SEED_DONE: Aarav=' + aarav.Id + ', Riya=' + riya.Id + ', Kabir=' + kabir.Id);
