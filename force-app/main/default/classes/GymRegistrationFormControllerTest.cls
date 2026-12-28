/**
 * @description Unit tests for GymRegistrationFormController covering full member form data,
 *              passport photo selection, supporting document previews, and empty/null cases.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions')
@IsTest
private class GymRegistrationFormControllerTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);

        List<Contact> trainers = TestDataFactory.createTrainers(1, true);
        List<Contact> members = TestDataFactory.createMembers(1, 'Active', true);
        Contact member = members[0];
        member.Assigned_Trainer__c = trainers[0].Id;
        member.External_Referral_Name__c = 'Friend Promo';
        member.MailingStreet = '123 MG Road';
        member.MailingCity = 'Bengaluru';
        member.MailingState = 'Karnataka';
        member.MailingCountry = 'India';
        member.MailingPostalCode = '560001';
        member.Gender__c = 'Male';
        member.Blood_Group__c = 'O+';
        member.Diet_Type__c = 'Veg';
        update member;

        TestDataFactory.createHealthAssessments(
            new List<Contact>{ member },
            176,
            74,
            Date.today(),
            true
        );

        List<Membership__c> plans = TestDataFactory.createMemberships(
            new List<Contact>{ member },
            '3 Month',
            'Active',
            Date.today(),
            Date.today().addDays(90),
            4000,
            false
        );
        plans[0].Is_Registration_Membership__c = true;
        insert plans;
        TestDataFactory.createPayments(plans, 4000, 'UPI', Date.today(), true);

        // Add an expired renewal membership (NOT flagged as registration membership) — must be excluded from PDF
        List<Membership__c> expiredPlans = TestDataFactory.createMemberships(
            new List<Contact>{ member },
            '1 Month',
            'Expired',
            Date.today().addDays(-120),
            Date.today().addDays(-90),
            1500,
            true
        );
        TestDataFactory.createPayments(expiredPlans, 1500, 'Cash', Date.today().addDays(-120), true);

        // Attach a passport photo image, a supporting ID image, and a PDF document
        ContentVersion photoCv = new ContentVersion(
            Title = 'Passport_Photo',
            Description = GymMemberPhotoService.PHOTO_TAG,
            PathOnClient = 'passport_photo.jpg',
            VersionData = Blob.valueOf('fake-photo-bytes'),
            FirstPublishLocationId = member.Id
        );
        ContentVersion idCv = new ContentVersion(
            Title = 'Aadhaar_Card',
            PathOnClient = 'aadhaar.png',
            VersionData = Blob.valueOf('fake-id-image-bytes'),
            FirstPublishLocationId = member.Id
        );
        ContentVersion pdfCv = new ContentVersion(
            Title = 'Medical_Report',
            PathOnClient = 'medical.pdf',
            VersionData = Blob.valueOf('fake-pdf-bytes'),
            FirstPublishLocationId = member.Id
        );
        insert new List<ContentVersion>{ photoCv, idCv, pdfCv };
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void controller_loadsAllSectionsPhotoAndDocuments_whenMemberHasData() {
        User adminUser = getAdminUser();
        Contact member = [SELECT Id FROM Contact WHERE RecordType.DeveloperName = 'Member' LIMIT 1];

        System.runAs(adminUser) {
            Test.startTest();
            PageReference pageRef = new PageReference('/apex/GymMemberRegistrationForm');
            pageRef.getParameters().put('id', member.Id);
            Test.setCurrentPage(pageRef);

            GymRegistrationFormController ctrl = new GymRegistrationFormController();
            Test.stopTest();

            Assert.isNotNull(ctrl.member, 'Member record should be loaded.');
            Assert.isTrue(ctrl.hasHealth, 'Latest Health Assessment should be loaded.');
            Assert.isTrue(ctrl.hasMembership, 'First-time registration Membership should be loaded.');
            Assert.areEqual(1, ctrl.recentMemberships.size(), 'Only the registration membership should appear (expired excluded).');
            Assert.areEqual('3 Month', ctrl.latestMembership.Package__c, 'Loaded membership should be the 3 Month registration plan.');
            Assert.isTrue(ctrl.hasPayments, 'Payments for the registration membership should be loaded.');
            Assert.areEqual(1, ctrl.payments.size(), 'Only payments linked to the registration membership should appear.');
            Assert.isTrue(ctrl.hasPhoto, 'Passport photo should be detected and encoded.');
            Assert.isTrue(ctrl.hasDocuments, 'Uploaded documents should be listed.');
            Assert.areEqual(3, ctrl.documents.size(), 'All 3 uploaded files should appear in documents list.');
            Assert.areEqual('Friend Promo', ctrl.referenceDisplay, 'External referral fallback should populate.');
            Assert.isTrue(String.isNotBlank(ctrl.formattedAddress), 'Formatted address should be populated.');
            Assert.areEqual(ctrl.hasLogo, ctrl.logoVersionId != null, 'logoVersionId should match hasLogo flag.');
        }
    }

    @IsTest
    static void controller_handlesNullAndNoAttachments_whenEdgeCasesOccur() {
        User adminUser = getAdminUser();
        Contact plainMember = TestDataFactory.createMembers(1, 'Active', true)[0];
        // Attach a generic image (no "photo" hint) and a large PDF to exercise fallback & size formatting branches
        Contact fallbackMember = TestDataFactory.createMembers(1, 'Active', true)[0];
        insert new List<ContentVersion>{
            new ContentVersion(
                Title = 'ID_Scan_Generic',
                PathOnClient = 'id_scan.jpg',
                VersionData = Blob.valueOf('x'.repeat(2048)),
                FirstPublishLocationId = fallbackMember.Id
            ),
            new ContentVersion(
                Title = 'Signed_Waiver',
                PathOnClient = 'waiver.doc',
                VersionData = Blob.valueOf('waiver content'),
                FirstPublishLocationId = fallbackMember.Id
            ),
            new ContentVersion(
                Title = 'Passport_Fallback',
                PathOnClient = 'passport_fallback.png',
                VersionData = Blob.valueOf('fallback photo bytes'),
                FirstPublishLocationId = fallbackMember.Id
            )
        };

        Id missingContactId = Id.valueOf(
            Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000'
        );
        System.runAs(adminUser) {
            Test.startTest();
            GymRegistrationFormController nullCtrl = new GymRegistrationFormController(null);
            GymRegistrationFormController missingCtrl = new GymRegistrationFormController(missingContactId);
            GymRegistrationFormController plainCtrl = new GymRegistrationFormController(plainMember.Id);
            GymRegistrationFormController fallbackCtrl = new GymRegistrationFormController(fallbackMember.Id);
            Test.stopTest();

            Assert.isNull(nullCtrl.member, 'Null contactId should leave member null.');
            Assert.isNull(missingCtrl.member, 'Non-existent contactId should leave member null.');
            Assert.isNotNull(plainCtrl.member, 'Plain member should load cleanly.');
            Assert.isFalse(plainCtrl.hasPhoto, 'Plain member should have no photo.');
            Assert.isFalse(plainCtrl.hasDocuments, 'Plain member should have no documents.');
            Assert.isFalse(plainCtrl.hasHealth, 'Plain member should have no health assessment.');
            Assert.isFalse(plainCtrl.hasMembership, 'Plain member should have no membership.');
            Assert.isFalse(plainCtrl.hasPayments, 'Plain member should have no payments.');
            Assert.isTrue(fallbackCtrl.hasPhoto, 'Generic image should fallback as passport photo.');
            Assert.areEqual(3, fallbackCtrl.documents.size(), 'All three uploaded files should be listed.');
        }
    }
}
