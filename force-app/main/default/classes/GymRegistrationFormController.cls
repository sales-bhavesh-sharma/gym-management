/**
 * @description Controller for the GymMemberRegistrationForm PDF Visualforce page
 *              matching the Body Zone Admission Form layout with logo, Reg. No.,
 *              passport-size photo, package table, office-use box, 20 rules, and
 *              Page 2+ supporting documents.
 */
@SuppressWarnings('PMD.ApexDoc, PMD.AvoidBooleanMethodParameters, PMD.CognitiveComplexity, PMD.CyclomaticComplexity, PMD.ExcessivePublicCount, PMD.NcssConstructorCount, PMD.NcssCount, PMD.NcssMethodCount, PMD.StdCyclomaticComplexity')
public with sharing class GymRegistrationFormController {

    private static final Set<String> IMAGE_EXTENSIONS = new Set<String>{
        'jpg', 'jpeg', 'png', 'gif'
    };
    private static final Integer TOTAL_PACKAGE_SLOTS = 5;

    public Contact member { get; private set; }
    public Health_Assessment__c latestHealth { get; private set; }
    public Membership__c latestMembership { get; private set; }
    public List<Membership__c> recentMemberships { get; private set; }
    public List<Integer> blankPackageRows { get; private set; }
    public List<Payment__c> payments { get; private set; }
    public Payment__c latestPayment { get; private set; }
    public Id logoVersionId { get; private set; }
    public Boolean hasLogo { get; private set; }
    public Id photoVersionId { get; private set; }
    public String photoTitle { get; private set; }
    public List<DocumentItem> documents { get; private set; }
    public String generatedDateStr { get; private set; }
    public String formattedAddress { get; private set; }
    public String referenceDisplay { get; private set; }
    public Decimal grandTotalAmount { get; private set; }
    public Decimal totalPaidAmount { get; private set; }
    public Decimal totalBalanceDue { get; private set; }
    public Boolean hasPhoto { get; private set; }
    public Boolean hasHealth { get; private set; }
    public Boolean hasMembership { get; private set; }
    public Boolean hasPayments { get; private set; }
    public Boolean hasDocuments { get; private set; }

    /**
     * @description Wrapper for displaying uploaded documents and embedded image previews in the PDF.
     */
    public class DocumentItem {
        public Id versionId { get; set; }
        public String title { get; set; }
        public String fileExtension { get; set; }
        public String sizeLabel { get; set; }
        public String createdDateStr { get; set; }
        public Boolean isImage { get; set; }
    }

    /**
     * @description Initializes admission form data from URL parameter 'id'.
     */
    public GymRegistrationFormController() {
        this(ApexPages.currentPage() != null ? ApexPages.currentPage().getParameters().get('id') : null);
    }

    /**
     * @description Initializes admission form data for the specified Contact ID.
     */
    public GymRegistrationFormController(Id contactId) {
        this.recentMemberships = new List<Membership__c>();
        this.blankPackageRows = new List<Integer>();
        this.payments = new List<Payment__c>();
        this.documents = new List<DocumentItem>();
        this.hasLogo = false;
        this.hasPhoto = false;
        this.hasHealth = false;
        this.hasMembership = false;
        this.hasPayments = false;
        this.hasDocuments = false;
        this.grandTotalAmount = 0;
        this.totalPaidAmount = 0;
        this.totalBalanceDue = 0;
        this.generatedDateStr = Datetime.now().format('dd-MMM-yyyy');

        if (contactId == null) {
            return;
        }

        loadMember(contactId);
        if (this.member == null) {
            return;
        }

        loadLogo();
        loadLatestHealth(contactId);
        loadMemberships(contactId);
        loadPayments(contactId);
        loadDocumentsAndPhoto(contactId);

        String safeName = String.isNotBlank(this.member.Name)
            ? this.member.Name.replaceAll('[^a-zA-Z0-9]+', '_')
            : 'Member';
        if (ApexPages.currentPage() != null && ApexPages.currentPage().getHeaders() != null) {
            ApexPages.currentPage().getHeaders().put(
                'Content-Disposition',
                'inline; filename="Admission_Form_' + safeName + '.pdf"'
            );
        }
    }

    private void loadLogo() {
        List<ContentAsset> assets = [
            SELECT ContentDocumentId
            FROM ContentAsset
            WHERE DeveloperName = 'Body_Zone_Logo'
            WITH USER_MODE
            LIMIT 1
        ];
        if (assets.isEmpty() || assets[0].ContentDocumentId == null) {
            return;
        }
        List<ContentVersion> versions = [
            SELECT Id
            FROM ContentVersion
            WHERE ContentDocumentId = :assets[0].ContentDocumentId
              AND IsLatest = true
            WITH USER_MODE
            LIMIT 1
        ];
        if (!versions.isEmpty()) {
            this.logoVersionId = versions[0].Id;
            this.hasLogo = true;
        }
    }

    private void loadMember(Id contactId) {
        List<Contact> found = [
            SELECT Id, Registration_Number__c, Name, FirstName, LastName, Phone, Email,
                   Gender__c, Marital_Status__c, Birthdate, Age__c, Date_of_Joining__c,
                   Payment_Status__c, Membership_End_Date__c, Total_Plan_Amount__c,
                   Total_Amount_Paid__c, Total_Pending_Due__c, Membership_Remarks__c, Description,
                   MailingStreet, MailingCity, MailingState, MailingPostalCode, MailingCountry,
                   Assigned_Trainer__r.Name, Referred_By__r.Name, External_Referral_Name__c,
                   Emergency_Contact_Name__c, Emergency_Relation__c, Emergency_Phone__c, Emergency_Email__c,
                   Blood_Group__c, Diet_Type__c, Target_Weight_kg__c, Allergies__c,
                   Health_Conditions__c, Medical_History__c
            FROM Contact
            WHERE Id = :contactId
            WITH USER_MODE
            LIMIT 1
        ];
        if (found.isEmpty()) {
            return;
        }
        this.member = found[0];
        this.formattedAddress = buildAddress(this.member);
        this.referenceDisplay = (this.member.Referred_By__r != null && String.isNotBlank(this.member.Referred_By__r.Name))
            ? this.member.Referred_By__r.Name
            : this.member.External_Referral_Name__c;
    }

    private void loadLatestHealth(Id contactId) {
        List<Health_Assessment__c> assessments = [
            SELECT Id, Name, Assessment_Date__c, Height_cm__c, Weight_kg__c, BMI__c,
                   Chest_cm__c, Waist_cm__c, Abdomen_cm__c, Hips_cm__c,
                   Arm_Right_cm__c, Arm_Left_cm__c, Thigh_Right_cm__c, Thigh_Left_cm__c,
                   Breakfast_Plan__c, Lunch_Plan__c, Dinner_Plan__c, Remarks__c
            FROM Health_Assessment__c
            WHERE Member__c = :contactId
            WITH USER_MODE
            ORDER BY Assessment_Date__c DESC, CreatedDate DESC
            LIMIT 1
        ];
        if (!assessments.isEmpty()) {
            this.latestHealth = assessments[0];
            this.hasHealth = true;
        }
    }

    private void loadMemberships(Id contactId) {
        this.recentMemberships = [
            SELECT Id, Name, Package__c, Membership_Type__c, Status__c,
                   Start_Date__c, End_Date__c, Plan_Amount__c, Total_Paid__c, Balance_Due__c
            FROM Membership__c
            WHERE Member__c = :contactId
              AND Is_Registration_Membership__c = true
            WITH USER_MODE
            ORDER BY CreatedDate ASC
            LIMIT 1
        ];
        if (!this.recentMemberships.isEmpty()) {
            this.latestMembership = this.recentMemberships[0];
            this.hasMembership = true;
            this.grandTotalAmount = this.latestMembership.Plan_Amount__c != null ? this.latestMembership.Plan_Amount__c : 0;
            this.totalPaidAmount = this.latestMembership.Total_Paid__c != null ? this.latestMembership.Total_Paid__c : 0;
            this.totalBalanceDue = this.latestMembership.Balance_Due__c != null ? this.latestMembership.Balance_Due__c : 0;
        }
        Integer remainingSlots = Math.max(0, TOTAL_PACKAGE_SLOTS - this.recentMemberships.size());
        for (Integer i = 0; i < remainingSlots; i++) {
            this.blankPackageRows.add(i);
        }
    }

    private void loadPayments(Id contactId) {
        if (this.latestMembership == null) {
            return;
        }
        this.payments = [
            SELECT Id, Name, Payment_Date__c, Amount__c, Mode_of_Payment__c, Notes__c, Membership__r.Name
            FROM Payment__c
            WHERE Membership__c = :this.latestMembership.Id
            WITH USER_MODE
            ORDER BY Payment_Date__c ASC, CreatedDate ASC
            LIMIT 15
        ];
        if (!this.payments.isEmpty()) {
            this.latestPayment = this.payments[0];
            this.hasPayments = true;
        }
    }

    private void loadDocumentsAndPhoto(Id contactId) {
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :contactId
            WITH USER_MODE
            LIMIT 25
        ];
        if (links.isEmpty()) {
            return;
        }

        Set<Id> docIds = new Set<Id>();
        for (ContentDocumentLink l : links) {
            docIds.add(l.ContentDocumentId);
        }

        List<ContentVersion> versions = [
            SELECT Id, Title, Description, FileExtension, ContentSize, CreatedDate, IsLatest
            FROM ContentVersion
            WHERE ContentDocumentId IN :docIds
              AND IsLatest = true
            WITH USER_MODE
            ORDER BY CreatedDate DESC
        ];

        ContentVersion chosenPhoto = null;

        // 1. Prioritize explicitly tagged member passport photo from the registration flow
        for (ContentVersion cv : versions) {
            String ext = cv.FileExtension != null ? cv.FileExtension.toLowerCase() : '';
            if (IMAGE_EXTENSIONS.contains(ext) && cv.Description == GymMemberPhotoService.PHOTO_TAG) {
                chosenPhoto = cv;
                break;
            }
        }

        // 2. Fallback: prefer image whose title hints at photo/passport/pic/selfie
        if (chosenPhoto == null) {
            for (ContentVersion cv : versions) {
                String ext = cv.FileExtension != null ? cv.FileExtension.toLowerCase() : '';
                if (!IMAGE_EXTENSIONS.contains(ext)) {
                    continue;
                }
                String lowerTitle = cv.Title != null ? cv.Title.toLowerCase() : '';
                if (lowerTitle.contains('photo') || lowerTitle.contains('passport') || lowerTitle.contains('pic') || lowerTitle.contains('selfie')) {
                    chosenPhoto = cv;
                    break;
                }
                if (chosenPhoto == null) {
                    chosenPhoto = cv;
                }
            }
        }

        if (chosenPhoto != null) {
            this.photoVersionId = chosenPhoto.Id;
            this.photoTitle = chosenPhoto.Title;
            this.hasPhoto = true;
        }

        for (ContentVersion cv : versions) {
            String ext = cv.FileExtension != null ? cv.FileExtension.toLowerCase() : '';
            DocumentItem item = new DocumentItem();
            item.versionId = cv.Id;
            item.title = cv.Title;
            item.fileExtension = String.isNotBlank(ext) ? ext.toUpperCase() : 'FILE';
            item.sizeLabel = formatFileSize(cv.ContentSize);
            item.createdDateStr = cv.CreatedDate != null ? cv.CreatedDate.format('dd-MMM-yyyy') : '';
            item.isImage = IMAGE_EXTENSIONS.contains(ext) && (chosenPhoto == null || cv.Id != chosenPhoto.Id);
            this.documents.add(item);
        }
        this.hasDocuments = !this.documents.isEmpty();
    }

    private static String buildAddress(Contact c) {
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
        if (String.isNotBlank(c.MailingCountry)) {
            parts.add(c.MailingCountry);
        }
        return String.join(parts, ', ');
    }

    private static String formatFileSize(Integer sizeBytes) {
        if (sizeBytes == null || sizeBytes <= 0) {
            return '0 KB';
        }
        if (sizeBytes < 1024) {
            return sizeBytes + ' B';
        }
        if (sizeBytes < 1048576) {
            return Math.round(sizeBytes / 1024.0) + ' KB';
        }
        return (Decimal.valueOf(sizeBytes) / 1048576.0).setScale(1) + ' MB';
    }
}
