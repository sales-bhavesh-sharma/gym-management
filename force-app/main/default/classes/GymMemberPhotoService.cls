/**
 * @description Invocable service that tags an uploaded ContentDocument as the member's
 *              official Passport-Size Photo so the PDF Registration Form places it accurately.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.NcssMethodCount, PMD.StdCyclomaticComplexity')
public with sharing class GymMemberPhotoService {

    public static final String PHOTO_TAG = 'MEMBER_PASSPORT_PHOTO';

    /**
     * @description Input wrapper for tagging a member passport photo from Screen Flow.
     */
    public class PhotoTagRequest {
        @InvocableVariable(label='Contact ID' required=true)
        public Id contactId;
        @InvocableVariable(label='Uploaded Photo Content Document IDs')
        public List<String> contentDocIds;
    }

    /**
     * @description Tags the first uploaded ContentDocument with Description = 'MEMBER_PASSPORT_PHOTO'
     *              and renames its Title to 'Passport_Photo_<MemberName>'.
     */
    @InvocableMethod(
        label='Tag Member Passport Photo'
        description='Marks the uploaded passport-size photo ContentDocument so the Registration Form PDF places it in the top-right photo box.'
    )
    public static void tagMemberPhoto(List<PhotoTagRequest> requests) {
        if (requests == null || requests.isEmpty()) {
            return;
        }

        Set<Id> contactIds = new Set<Id>();
        Map<Id, Id> docIdByContactId = new Map<Id, Id>();
        for (PhotoTagRequest req : requests) {
            if (req == null || req.contactId == null || req.contentDocIds == null || req.contentDocIds.isEmpty()) {
                continue;
            }
            if (String.isBlank(req.contentDocIds[0])) {
                continue;
            }
            contactIds.add(req.contactId);
            docIdByContactId.put(req.contactId, (Id) req.contentDocIds[0]);
        }

        if (docIdByContactId.isEmpty()) {
            return;
        }

        Map<Id, Contact> contactsById = new Map<Id, Contact>([
            SELECT Id, Name
            FROM Contact
            WHERE Id IN :contactIds
            WITH USER_MODE
        ]);

        Set<Id> docIds = new Set<Id>(docIdByContactId.values());
        Map<Id, ContentDocument> docsById = new Map<Id, ContentDocument>([
            SELECT Id, Title, Description
            FROM ContentDocument
            WHERE Id IN :docIds
            WITH USER_MODE
        ]);

        List<ContentDocument> docsToUpdate = new List<ContentDocument>();
        for (Id cId : docIdByContactId.keySet()) {
            Id docId = docIdByContactId.get(cId);
            ContentDocument doc = docsById.get(docId);
            if (doc == null) {
                continue;
            }
            Contact c = contactsById.get(cId);
            String safeName = (c != null && String.isNotBlank(c.Name))
                ? c.Name.replaceAll('[^a-zA-Z0-9]+', '_')
                : 'Member';
            doc.Title = 'Passport_Photo_' + safeName;
            doc.Description = PHOTO_TAG;
            docsToUpdate.add(doc);
        }

        if (!docsToUpdate.isEmpty()) {
            Database.update(docsToUpdate, AccessLevel.USER_MODE);
        }
    }
}
