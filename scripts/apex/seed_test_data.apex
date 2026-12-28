// Seed genuine test records for Body Zone Gym Management
Map<String, Schema.RecordTypeInfo> rtMap = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName();
Id memberRtId = rtMap.get('Member').getRecordTypeId();
Id trainerRtId = rtMap.get('Trainer').getRecordTypeId();

// 1. Create 4 Gym Branch Accounts
List<Account> branches = new List<Account>{
    new Account(Name = 'Body Zone - Vaishali Nagar', Phone = '9829011223', BillingCity = 'Jaipur', BillingState = 'Rajasthan', BillingCountry = 'India'),
    new Account(Name = 'Body Zone - Malviya Nagar', Phone = '9829011224', BillingCity = 'Jaipur', BillingState = 'Rajasthan', BillingCountry = 'India'),
    new Account(Name = 'Body Zone - Raja Park', Phone = '9829011225', BillingCity = 'Jaipur', BillingState = 'Rajasthan', BillingCountry = 'India'),
    new Account(Name = 'Body Zone - C-Scheme', Phone = '9829011226', BillingCity = 'Jaipur', BillingState = 'Rajasthan', BillingCountry = 'India')
};
insert branches;

// 2. Create 4 Trainer Contacts
List<Contact> trainers = new List<Contact>{
    new Contact(RecordTypeId = trainerRtId, AccountId = branches[0].Id, FirstName = 'Vikram', LastName = 'Rathore', Phone = '9811100001', Email = 'vikram.rathore@bodyzone.in', Description = 'Senior Strength & Conditioning Coach'),
    new Contact(RecordTypeId = trainerRtId, AccountId = branches[0].Id, FirstName = 'Priya', LastName = 'Sharma', Phone = '9811100002', Email = 'priya.sharma@bodyzone.in', Description = 'Certified Nutritionist & Functional Trainer'),
    new Contact(RecordTypeId = trainerRtId, AccountId = branches[1].Id, FirstName = 'Rohan', LastName = 'Verma', Phone = '9811100003', Email = 'rohan.verma@bodyzone.in', Description = 'HIIT & Weight Loss Specialist'),
    new Contact(RecordTypeId = trainerRtId, AccountId = branches[2].Id, FirstName = 'Neha', LastName = 'Kapoor', Phone = '9811100004', Email = 'neha.kapoor@bodyzone.in', Description = 'Yoga, Mobility & Core Trainer')
};
insert trainers;

// 3. Create 6 Member Contacts (first 4, then 2 with referrals)
List<Contact> membersBatch1 = new List<Contact>{
    new Contact(
        RecordTypeId = memberRtId, AccountId = branches[0].Id, FirstName = 'Aarav', LastName = 'Mehta',
        Phone = '9829500001', Email = 'aarav.mehta@example.com', Birthdate = Date.newInstance(1996, 5, 14),
        Gender__c = 'Male', Date_of_Joining__c = Date.today().addDays(-120),
        Assigned_Trainer__c = trainers[0].Id, Blood_Group__c = 'O+', Diet_Type__c = 'Non Veg',
        Food_Likes__c = 'Eggs, Grilled Chicken, Oats', Food_Dislikes__c = 'Bitter Gourd',
        Eat_Out__c = 'Once a week', Allergies__c = 'None', Sweet_Tooth__c = 'Moderate',
        Health_Conditions__c = 'Cholesterol', Target_Weight_kg__c = 74.0,
        Emergency_Contact_Name__c = 'Rajesh Mehta', Emergency_Relation__c = 'Father', Emergency_Phone__c = '9829500101'
    ),
    new Contact(
        RecordTypeId = memberRtId, AccountId = branches[0].Id, FirstName = 'Ananya', LastName = 'Singh',
        Phone = '9829500002', Email = 'ananya.singh@example.com', Birthdate = Date.newInstance(1999, 8, 22),
        Gender__c = 'Female', Date_of_Joining__c = Date.today().addDays(-45),
        Assigned_Trainer__c = trainers[1].Id, Blood_Group__c = 'A+', Diet_Type__c = 'Veg',
        Food_Likes__c = 'Paneer, Sprouts, Smoothies', Food_Dislikes__c = 'Mushrooms',
        Eat_Out__c = 'Rarely', Allergies__c = 'Peanuts', Sweet_Tooth__c = 'Low',
        Health_Conditions__c = 'PCOD / PCOS;Thyroid', Target_Weight_kg__c = 58.0,
        Emergency_Contact_Name__c = 'Sunita Singh', Emergency_Relation__c = 'Mother', Emergency_Phone__c = '9829500102'
    ),
    new Contact(
        RecordTypeId = memberRtId, AccountId = branches[1].Id, FirstName = 'Kabir', LastName = 'Malhotra',
        Phone = '9829500003', Email = 'kabir.malhotra@example.com', Birthdate = Date.newInstance(1992, 11, 3),
        Gender__c = 'Male', Date_of_Joining__c = Date.today().addDays(-180),
        Assigned_Trainer__c = trainers[2].Id, Blood_Group__c = 'B+', Diet_Type__c = 'Egg',
        Food_Likes__c = 'Boiled Eggs, Dal, Rice', Food_Dislikes__c = 'Spinach',
        Eat_Out__c = 'Twice a week', Allergies__c = 'Lactose', Sweet_Tooth__c = 'High',
        Health_Conditions__c = 'Hypertension (BP)', Target_Weight_kg__c = 80.0,
        Emergency_Contact_Name__c = 'Meera Malhotra', Emergency_Relation__c = 'Spouse', Emergency_Phone__c = '9829500103'
    ),
    new Contact(
        RecordTypeId = memberRtId, AccountId = branches[2].Id, FirstName = 'Sneha', LastName = 'Joshi',
        Phone = '9829500004', Email = 'sneha.joshi@example.com', Birthdate = Date.newInstance(1994, 2, 19),
        Gender__c = 'Female', Date_of_Joining__c = Date.today().addDays(-210),
        Assigned_Trainer__c = trainers[3].Id, Blood_Group__c = 'AB+', Diet_Type__c = 'Veg',
        Food_Likes__c = 'Salads, Quinoa, Dosa', Food_Dislikes__c = 'Fried Food',
        Eat_Out__c = 'Once a month', Allergies__c = 'None', Sweet_Tooth__c = 'Low',
        Health_Conditions__c = 'Migraine', Target_Weight_kg__c = 60.0,
        Emergency_Contact_Name__c = 'Amit Joshi', Emergency_Relation__c = 'Brother', Emergency_Phone__c = '9829500104'
    )
};
insert membersBatch1;

List<Contact> membersBatch2 = new List<Contact>{
    new Contact(
        RecordTypeId = memberRtId, AccountId = branches[0].Id, FirstName = 'Devansh', LastName = 'Gupta',
        Phone = '9829500005', Email = 'devansh.gupta@example.com', Birthdate = Date.newInstance(2001, 7, 10),
        Gender__c = 'Male', Date_of_Joining__c = Date.today().addDays(-5),
        Assigned_Trainer__c = trainers[0].Id, Referred_By__c = membersBatch1[0].Id,
        Blood_Group__c = 'O-', Diet_Type__c = 'Non Veg',
        Target_Weight_kg__c = 70.0,
        Emergency_Contact_Name__c = 'Sanjay Gupta', Emergency_Relation__c = 'Father', Emergency_Phone__c = '9829500105'
    ),
    new Contact(
        RecordTypeId = memberRtId, AccountId = branches[3].Id, FirstName = 'Riya', LastName = 'Agarwal',
        Phone = '9829500006', Email = 'riya.agarwal@example.com', Birthdate = Date.newInstance(1997, 12, 28),
        Gender__c = 'Female', Date_of_Joining__c = Date.today(),
        Assigned_Trainer__c = trainers[1].Id, Referred_By__c = membersBatch1[1].Id,
        Blood_Group__c = 'B-', Diet_Type__c = 'Veg',
        Target_Weight_kg__c = 55.0,
        Emergency_Contact_Name__c = 'Pooja Agarwal', Emergency_Relation__c = 'Sister', Emergency_Phone__c = '9829500106'
    )
};
insert membersBatch2;

List<Contact> allMembers = new List<Contact>();
allMembers.addAll(membersBatch1);
allMembers.addAll(membersBatch2);

// 4. Create Memberships in 2 batches so Before-Save Flow links Previous_Membership__c
List<Membership__c> mshipsBatch1 = new List<Membership__c>{
    // Aarav: 1 Year Active plan
    new Membership__c(Member__c = allMembers[0].Id, Package__c = '1 Year', Start_Date__c = Date.today().addDays(-120), End_Date__c = Date.today().addDays(245), Status__c = 'Active', Plan_Amount__c = 14000),
    // Ananya: 3 Month Active plan
    new Membership__c(Member__c = allMembers[1].Id, Package__c = '3 Month', Start_Date__c = Date.today().addDays(-45), End_Date__c = Date.today().addDays(45), Status__c = 'Active', Plan_Amount__c = 4500),
    // Kabir: Historical 3 Month plan (ended 3 days ago)
    new Membership__c(Member__c = allMembers[2].Id, Package__c = '3 Month', Start_Date__c = Date.today().addDays(-93), End_Date__c = Date.today().addDays(-3), Status__c = 'Expired', Plan_Amount__c = 4500),
    // Sneha: Historical 6 Month plan (ended 25 days ago)
    new Membership__c(Member__c = allMembers[3].Id, Package__c = '6 Month', Start_Date__c = Date.today().addDays(-205), End_Date__c = Date.today().addDays(-25), Status__c = 'Expired', Plan_Amount__c = 8000)
};
insert mshipsBatch1;

List<Membership__c> mshipsBatch2 = new List<Membership__c>{
    // Kabir: Renews within 3 days -> Flow sets Membership_Type__c = 'Renewal'
    new Membership__c(Member__c = allMembers[2].Id, Package__c = '6 Month', Start_Date__c = Date.today(), End_Date__c = Date.today().addDays(180), Status__c = 'Active', Plan_Amount__c = 8000),
    // Sneha: Returns after 25 days gap -> Flow sets Membership_Type__c = 'Returning'
    new Membership__c(Member__c = allMembers[3].Id, Package__c = '3 Month', Start_Date__c = Date.today(), End_Date__c = Date.today().addDays(90), Status__c = 'Active', Plan_Amount__c = 4500),
    // Devansh: New 1 Month plan
    new Membership__c(Member__c = allMembers[4].Id, Package__c = '1 Month', Start_Date__c = Date.today().addDays(-5), End_Date__c = Date.today().addDays(25), Status__c = 'Active', Plan_Amount__c = 2000),
    // Riya: Trial plan
    new Membership__c(Member__c = allMembers[5].Id, Package__c = 'Trial', Start_Date__c = Date.today(), End_Date__c = Date.today().addDays(7), Status__c = 'Active', Plan_Amount__c = 500)
};
insert mshipsBatch2;

// 5. Create 8 Payment records (including part-payments so Balance_Due__c > 0 on Devansh & Sneha)
List<Payment__c> payments = new List<Payment__c>{
    new Payment__c(Membership__c = mshipsBatch1[0].Id, Member__c = allMembers[0].Id, Payment_Date__c = Date.today().addDays(-120), Amount__c = 14000, Mode_of_Payment__c = 'Bank Transfer', Notes__c = 'Annual plan full payment'),
    new Payment__c(Membership__c = mshipsBatch1[1].Id, Member__c = allMembers[1].Id, Payment_Date__c = Date.today().addDays(-45), Amount__c = 4500, Mode_of_Payment__c = 'PhonePe', Notes__c = 'UPI Ref #PP9921'),
    new Payment__c(Membership__c = mshipsBatch1[2].Id, Member__c = allMembers[2].Id, Payment_Date__c = Date.today().addDays(-93), Amount__c = 4500, Mode_of_Payment__c = 'Card', Notes__c = 'Prior plan full payment'),
    new Payment__c(Membership__c = mshipsBatch1[3].Id, Member__c = allMembers[3].Id, Payment_Date__c = Date.today().addDays(-205), Amount__c = 8000, Mode_of_Payment__c = 'UPI', Notes__c = 'Prior 6M plan paid'),
    // Kabir: Paid 5000 upfront + 3000 installment = 8000 (Paid in full)
    new Payment__c(Membership__c = mshipsBatch2[0].Id, Member__c = allMembers[2].Id, Payment_Date__c = Date.today().addDays(-1), Amount__c = 5000, Mode_of_Payment__c = 'Paytm', Notes__c = 'Renewal Installment 1'),
    new Payment__c(Membership__c = mshipsBatch2[0].Id, Member__c = allMembers[2].Id, Payment_Date__c = Date.today(), Amount__c = 3000, Mode_of_Payment__c = 'Cash', Notes__c = 'Renewal Installment 2'),
    // Sneha: Paid 2500 out of 4500 (2000 Due!)
    new Payment__c(Membership__c = mshipsBatch2[1].Id, Member__c = allMembers[3].Id, Payment_Date__c = Date.today(), Amount__c = 2500, Mode_of_Payment__c = 'PhonePe', Notes__c = 'Part payment; 2000 pending'),
    // Devansh: Paid 1000 out of 2000 (1000 Due!)
    new Payment__c(Membership__c = mshipsBatch2[2].Id, Member__c = allMembers[4].Id, Payment_Date__c = Date.today().addDays(-5), Amount__c = 1000, Mode_of_Payment__c = 'Cash', Notes__c = 'Booking advance; 1000 due'),
    // Riya: Paid 500 Trial
    new Payment__c(Membership__c = mshipsBatch2[3].Id, Member__c = allMembers[5].Id, Payment_Date__c = Date.today(), Amount__c = 500, Mode_of_Payment__c = 'UPI', Notes__c = '7-day Trial fee')
};
insert payments;

// 6. Create 5 Health_Assessment__c records
List<Health_Assessment__c> assessments = new List<Health_Assessment__c>{
    new Health_Assessment__c(
        Member__c = allMembers[0].Id, Assessment_Date__c = Date.today().addDays(-30),
        Height_cm__c = 176.0, Weight_kg__c = 79.5, Arm_Right_cm__c = 34.5, Arm_Left_cm__c = 34.0,
        Chest_cm__c = 101.0, Waist_cm__c = 86.0, Abdomen_cm__c = 89.0, Hips_cm__c = 98.0,
        Thigh_Right_cm__c = 56.0, Thigh_Left_cm__c = 55.5,
        Breakfast_Plan__c = '4 Egg Whites + 50g Oats with Skim Milk',
        Lunch_Plan__c = '150g Grilled Chicken, 1 Cup Brown Rice, Salad',
        Dinner_Plan__c = '150g Fish/Paneer + Steamed Broccoli & Soup',
        Remarks__c = 'Good strength progression; target 2.5L water daily.'
    ),
    new Health_Assessment__c(
        Member__c = allMembers[1].Id, Assessment_Date__c = Date.today().addDays(-15),
        Height_cm__c = 162.0, Weight_kg__c = 64.0, Arm_Right_cm__c = 28.0, Arm_Left_cm__c = 28.0,
        Chest_cm__c = 88.0, Waist_cm__c = 76.0, Abdomen_cm__c = 81.0, Hips_cm__c = 96.0,
        Thigh_Right_cm__c = 52.0, Thigh_Left_cm__c = 52.0,
        Breakfast_Plan__c = 'Moong Dal Chilla (2) + Mint Chutney + Green Tea',
        Lunch_Plan__c = '100g Paneer Bhurji, 2 Multigrain Roti, Cucumber Salad',
        Dinner_Plan__c = 'Vegetable Quinoa Bowl + Roasted Makhana',
        Remarks__c = 'Focus on low-GI carbs for PCOS management.'
    ),
    new Health_Assessment__c(
        Member__c = allMembers[2].Id, Assessment_Date__c = Date.today(),
        Height_cm__c = 178.0, Weight_kg__c = 88.0, Arm_Right_cm__c = 36.0, Arm_Left_cm__c = 35.5,
        Chest_cm__c = 106.0, Waist_cm__c = 94.0, Abdomen_cm__c = 97.0, Hips_cm__c = 102.0,
        Thigh_Right_cm__c = 59.0, Thigh_Left_cm__c = 58.5,
        Breakfast_Plan__c = '3 Boiled Eggs + 2 Brown Bread + Black Coffee',
        Lunch_Plan__c = '1 Bowl Dal, 1 Cup Rice, Mixed Veg, Curd',
        Dinner_Plan__c = '2 Egg Omelette + Stir-fried Greens',
        Remarks__c = 'Monitor BP before heavy compound lifts.'
    ),
    new Health_Assessment__c(
        Member__c = allMembers[3].Id, Assessment_Date__c = Date.today(),
        Height_cm__c = 165.0, Weight_kg__c = 66.0, Arm_Right_cm__c = 29.5, Arm_Left_cm__c = 29.0,
        Chest_cm__c = 90.0, Waist_cm__c = 79.0, Abdomen_cm__c = 83.0, Hips_cm__c = 97.0,
        Thigh_Right_cm__c = 54.0, Thigh_Left_cm__c = 54.0,
        Breakfast_Plan__c = 'Sprouts Salad + 1 Apple + Chia Seed Water',
        Lunch_Plan__c = '2 Jowar Roti, Sabzi, Buttermilk',
        Dinner_Plan__c = 'Clear Veg Soup + 100g Tofu',
        Remarks__c = 'Returning member; start with 2 weeks mobility & core.'
    ),
    new Health_Assessment__c(
        Member__c = allMembers[4].Id, Assessment_Date__c = Date.today().addDays(-4),
        Height_cm__c = 173.0, Weight_kg__c = 64.5, Arm_Right_cm__c = 30.0, Arm_Left_cm__c = 29.8,
        Chest_cm__c = 92.0, Waist_cm__c = 77.0, Abdomen_cm__c = 79.0, Hips_cm__c = 91.0,
        Thigh_Right_cm__c = 51.0, Thigh_Left_cm__c = 51.0,
        Breakfast_Plan__c = 'Banana Peanut Butter Shake + 3 Whole Eggs',
        Lunch_Plan__c = '200g Chicken Curry, 2 Cups Rice, Salad',
        Dinner_Plan__c = '200g Paneer/Chicken + 2 Roti',
        Remarks__c = 'Lean bulk goal (+5.5 kg target).'
    )
};
insert assessments;

// 7. Create 5 Monthly_Attendance__c records (Before-Save Flow auto-sets Unique_Member_Month__c)
List<Monthly_Attendance__c> attendances = new List<Monthly_Attendance__c>{
    new Monthly_Attendance__c(
        Member__c = allMembers[0].Id, Month_Year__c = '2026-12',
        Daily_Log_JSON__c = '{"1":"P","2":"P"}',
        Total_Present_Days__c = 2, Total_Absent_Days__c = 0, Total_Holiday_Days__c = 0
    ),
    new Monthly_Attendance__c(
        Member__c = allMembers[1].Id, Month_Year__c = '2026-12',
        Daily_Log_JSON__c = '{"1":"P","2":"A"}',
        Total_Present_Days__c = 1, Total_Absent_Days__c = 1, Total_Holiday_Days__c = 0
    ),
    new Monthly_Attendance__c(
        Member__c = allMembers[2].Id, Month_Year__c = '2026-11',
        Daily_Log_JSON__c = '{"1":"P","2":"P","3":"P","4":"A","5":"P","6":"H","7":"P","8":"P","9":"P","10":"P","11":"A","12":"P"}',
        Total_Present_Days__c = 9, Total_Absent_Days__c = 2, Total_Holiday_Days__c = 1
    ),
    new Monthly_Attendance__c(
        Member__c = allMembers[3].Id, Month_Year__c = '2026-12',
        Daily_Log_JSON__c = '{"1":"A","2":"P"}',
        Total_Present_Days__c = 1, Total_Absent_Days__c = 1, Total_Holiday_Days__c = 0
    ),
    new Monthly_Attendance__c(
        Member__c = allMembers[4].Id, Month_Year__c = '2026-12',
        Daily_Log_JSON__c = '{"1":"P","2":"P"}',
        Total_Present_Days__c = 2, Total_Absent_Days__c = 0, Total_Holiday_Days__c = 0
    )
};
insert attendances;

System.debug('SUCCESS: Seeded ' + branches.size() + ' Accounts, ' + trainers.size() + ' Trainers, ' + allMembers.size() + ' Members, ' + (mshipsBatch1.size() + mshipsBatch2.size()) + ' Memberships, ' + payments.size() + ' Payments, ' + assessments.size() + ' Health Assessments, ' + attendances.size() + ' Monthly Attendances.');
