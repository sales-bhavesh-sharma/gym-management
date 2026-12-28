/**
 * @description Unit tests for GymMemberPhotoService covering tagging, edge cases, and PDF detection.
 */
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation, PMD.MethodNamingConventions')
@IsTest
private class GymMemberPhotoServiceTest {

    @TestSetup
    static void setupData() {
        TestDataFactory.createAdminUser(true);
        TestDataFactory.createMembers(1, 'Active', true);
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias LIKE 'ga%' ORDER BY CreatedDate DESC LIMIT 1];
    }

    @IsTest
    static void tagMemberPhoto_setsTagAndTitle_whenContentDocProvided() {
        User adminUser = getAdminUser();
        Contact member = [SELECT Id, Name FROM Contact WHERE RecordType.DeveloperName = 'Member' LIMIT 1];

        System.runAs(adminUser) {
            ContentVersion cv = new ContentVersion(
                Title = 'WhatsApp Image 2026-12-22',
                PathOnClient = 'whatsapp_image.jpg',
                VersionData = Blob.valueOf('photo-bytes'),
                FirstPublishLocationId = member.Id
            );
            insert cv;

            Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id LIMIT 1].ContentDocumentId;

            GymMemberPhotoService.PhotoTagRequest req = new GymMemberPhotoService.PhotoTagRequest();
            req.contactId = member.Id;
            req.contentDocIds = new List<String>{ String.valueOf(docId) };

            Test.startTest();
            GymMemberPhotoService.tagMemberPhoto(new List<GymMemberPhotoService.PhotoTagRequest>{ req });
            GymRegistrationFormController formCtrl = new GymRegistrationFormController(member.Id);
            Test.stopTest();

            ContentDocument updated = [
                SELECT Title, Description
                FROM ContentDocument
                WHERE Id = :docId
                LIMIT 1
            ];
            Assert.areEqual(
                GymMemberPhotoService.PHOTO_TAG,
                updated.Description,
                'Photo Description should be tagged as MEMBER_PASSPORT_PHOTO.'
            );
            Assert.isTrue(
                updated.Title.startsWith('Passport_Photo_'),
                'Photo Title should be renamed with Passport_Photo_ prefix.'
            );
            Assert.isTrue(formCtrl.hasPhoto, 'Registration Form Controller should detect tagged photo.');
            Assert.areEqual(cv.Id, formCtrl.photoVersionId, 'Tagged photo version should be selected for top-right box.');
        }
    }

    @IsTest
    static void tagMemberPhoto_handlesNullAndEmptyRequests_whenNoPhotoUploaded() {
        User adminUser = getAdminUser();
        Contact member = [SELECT Id FROM Contact WHERE RecordType.DeveloperName = 'Member' LIMIT 1];

        GymMemberPhotoService.PhotoTagRequest emptyReq = new GymMemberPhotoService.PhotoTagRequest();
        emptyReq.contactId = member.Id;
        emptyReq.contentDocIds = new List<String>();

        GymMemberPhotoService.PhotoTagRequest blankDocReq = new GymMemberPhotoService.PhotoTagRequest();
        blankDocReq.contactId = member.Id;
        blankDocReq.contentDocIds = new List<String>{ '' };

        GymMemberPhotoService.PhotoTagRequest missingDocReq = new GymMemberPhotoService.PhotoTagRequest();
        missingDocReq.contactId = member.Id;
        missingDocReq.contentDocIds = new List<String>{
            ContentDocument.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000'
        };

        System.runAs(adminUser) {
            Test.startTest();
            GymMemberPhotoService.tagMemberPhoto(null);
            GymMemberPhotoService.tagMemberPhoto(new List<GymMemberPhotoService.PhotoTagRequest>{ emptyReq });
            GymMemberPhotoService.tagMemberPhoto(new List<GymMemberPhotoService.PhotoTagRequest>{ blankDocReq });
            GymMemberPhotoService.tagMemberPhoto(new List<GymMemberPhotoService.PhotoTagRequest>{ missingDocReq });
            Test.stopTest();

            Integer docCount = [
                SELECT COUNT()
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :member.Id
            ];
            Assert.areEqual(0, docCount, 'No documents should be created or modified for empty requests.');
        }
    }
}
