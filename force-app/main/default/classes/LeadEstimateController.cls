public with sharing class LeadEstimateController {

    // Wrapper for product search results
    public class ProductWrapper {
        @AuraEnabled public String productId;
        @AuraEnabled public String productCode;
        @AuraEnabled public String productName;
        @AuraEnabled public Decimal unitPrice;
        @AuraEnabled public String currencyCode;
        @AuraEnabled public Decimal gstRate;

        public ProductWrapper(PricebookEntry pbe) {
            this.productId    = pbe.Product2Id;
            this.productCode  = pbe.Product2.ProductCode;
            this.productName  = pbe.Product2.Name;
            this.unitPrice    = pbe.UnitPrice;
            this.currencyCode = pbe.CurrencyIsoCode;
            this.gstRate      = pbe.Product2.GST__c;
        }
    }

    // Wrapper for estimate line items (used for JSON serialization)
    public class EstimateLineItem {
        @AuraEnabled public String productId;
        @AuraEnabled public String productCode;
        @AuraEnabled public String productName;
        @AuraEnabled public Decimal unitPrice;
        @AuraEnabled public Integer quantity;
        @AuraEnabled public Decimal lineTotal;
        @AuraEnabled public String currencyCode;
    }

    // ─────────────────────────────────────────────
    // Search products from default pricebook
    // ─────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static List<ProductWrapper> searchProducts(String searchTerm) {
        if (String.isBlank(searchTerm) || searchTerm.trim().length() < 2) {
            return new List<ProductWrapper>();
        }

        String keyword = '%' + searchTerm.trim() + '%';

        Id standardPricebookId = getDefaultPricebookId();
        if (standardPricebookId == null) {
            AuraHandledException auraEx = new AuraHandledException('No active standard pricebook found.');
            auraEx.setMessage('No active standard pricebook found.');
            throw auraEx;
        }

        List<PricebookEntry> entries = [
            SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, UnitPrice, CurrencyIsoCode, Product2.GST__c
            FROM PricebookEntry
            WHERE Pricebook2Id = :standardPricebookId
              AND IsActive = TRUE
              AND (Product2.Name LIKE :keyword OR Product2.ProductCode LIKE :keyword)
            ORDER BY Product2.Name ASC
            LIMIT 50
        ];

        List<ProductWrapper> results = new List<ProductWrapper>();
        for (PricebookEntry pbe : entries) {
            results.add(new ProductWrapper(pbe));
        }
        return results;
    }

    // ─────────────────────────────────────────────
    // Save estimate JSON to Lead field
    // ─────────────────────────────────────────────
    @AuraEnabled
        public static void saveEstimate(Id leadId, String estimateJson) {
            if (leadId == null) {
                AuraHandledException auraEx = new AuraHandledException('Invalid parameters provided.');
                auraEx.setMessage('Invalid parameters provided.');
                throw auraEx;
            }
            try {
                Lead leadToUpdate = new Lead(
                    Id = leadId,
                    Estimate_Json__c = String.isBlank(estimateJson) ? null : estimateJson
                );
                update leadToUpdate;
            } catch (DmlException e) {
                AuraHandledException auraEx = new AuraHandledException('Failed to save estimate: ' + e.getDmlMessage(0));
                auraEx.setMessage('Failed to save estimate: ' + e.getDmlMessage(0));
                throw auraEx;
            }
        }

    // ─────────────────────────────────────────────
    // Generate PDF and store as Attachment on Lead
    // ─────────────────────────────────────────────
    @AuraEnabled
    public static void generateAndAttachPDF(Id leadId) {
        if (leadId == null) {
            AuraHandledException auraEx = new AuraHandledException('Lead ID is required.');
            auraEx.setMessage('Lead ID is required.');
            throw auraEx;
        }
        try {
            PageReference pdfPage = Page.LeadEstimatePDF;
            pdfPage.getParameters().put('leadId', leadId);

            Blob pdfBlob;
            if (Test.isRunningTest()) {
                pdfBlob = Blob.valueOf('PDF_PLACEHOLDER');
            } else {
                pdfBlob = pdfPage.getContentAsPDF();
            }

            String timestamp = Datetime.now().format('yyyy-MM-dd_HH-mm-ss');
            String title     = 'Estimate_' + timestamp;

            ContentVersion cv = new ContentVersion(
                Title          = title,
                PathOnClient   = title + '.pdf',
                VersionData    = pdfBlob,
                IsMajorVersion = true
            );
            insert cv;

            ContentVersion inserted = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id LIMIT 1];
            ContentDocumentLink cdl = new ContentDocumentLink(
                ContentDocumentId = inserted.ContentDocumentId,
                LinkedEntityId    = leadId,
                ShareType         = 'V',
                Visibility        = 'AllUsers'
            );
            insert cdl;

        } catch (Exception e) {
            AuraHandledException auraEx = new AuraHandledException('Failed to generate PDF: ' + e.getMessage());
            auraEx.setMessage('Failed to generate PDF: ' + e.getMessage());
            throw auraEx;
        }
    }

    // ─────────────────────────────────────────────
    // Get existing estimate JSON from Lead
    // ─────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static String getExistingEstimate(Id leadId) {
        if (leadId == null) {
            AuraHandledException auraEx = new AuraHandledException('Lead ID is required.');
            auraEx.setMessage('Lead ID is required.');
            throw auraEx;
        }

        List<Lead> leads = [
            SELECT Estimate_Json__c
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        if (leads.isEmpty()) {
            AuraHandledException auraEx = new AuraHandledException('Lead not found.');
            auraEx.setMessage('Lead not found.');
            throw auraEx;
        }

        return leads[0].Estimate_Json__c;
    }

    // ─────────────────────────────────────────────
    // Get Lead data for VF PDF rendering
    // ─────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getLeadForPDF(Id leadId) {
        List<Lead> leads = [
            SELECT Id, FirstName, LastName, Company, Email, Phone, Estimate_Json__c
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        if (leads.isEmpty()) {
            AuraHandledException auraEx = new AuraHandledException('Lead not found.');
            auraEx.setMessage('Lead not found.');
            throw auraEx;
        }

        Lead l = leads[0];
        Map<String, Object> result = new Map<String, Object>();
        result.put('name', (l.FirstName != null ? l.FirstName + ' ' : '') + l.LastName);
        result.put('company', l.Company);
        result.put('email', l.Email);
        result.put('phone', l.Phone);
        result.put('estimateJson', l.Estimate_Json__c);
        return result;
    }

    // ─────────────────────────────────────────────
    // Private helper: get default pricebook ID
    // ─────────────────────────────────────────────
    @TestVisible
    private static Id getDefaultPricebookId() {
        if (Test.isRunningTest()) {
            return Test.getStandardPricebookId();
        }
        List<Pricebook2> pbs = [
            SELECT Id FROM Pricebook2
            WHERE IsStandard = TRUE AND IsActive = TRUE
            LIMIT 1
        ];
        return pbs.isEmpty() ? null : pbs[0].Id;
    }


    @AuraEnabled(cacheable=false)
    public static Id getEstimatePDFUrl(Id leadId) {
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, ContentDocument.CreatedDate
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :leadId
            AND ContentDocument.Title LIKE 'Estimate_%'
            ORDER BY ContentDocument.CreatedDate DESC
            LIMIT 1
        ];
        return links.isEmpty() ? null : links[0].ContentDocumentId;
    }


    @AuraEnabled
    public static void sendEstimateEmail(Id leadId) {
        List<Lead> leads = [
            SELECT FirstName, LastName, Email FROM Lead WHERE Id = :leadId LIMIT 1
        ];
        if (leads.isEmpty() || String.isBlank(leads[0].Email)) {
            AuraHandledException auraEx = new AuraHandledException('No email address found on this Lead.');
            auraEx.setMessage('No email address found on this Lead.');
            throw auraEx;
        }

        // Get latest estimate PDF
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, ContentDocument.Title
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :leadId
            AND ContentDocument.Title LIKE 'Estimate_%'
            ORDER BY ContentDocument.CreatedDate DESC
            LIMIT 1
        ];
        if (links.isEmpty()) {
            AuraHandledException auraEx = new AuraHandledException('No estimate PDF found. Please generate one first.');
            auraEx.setMessage('No estimate PDF found. Please generate one first.');
            throw auraEx;
        }

        ContentVersion cv = [
            SELECT VersionData, Title
            FROM ContentVersion
            WHERE ContentDocumentId = :links[0].ContentDocumentId
            AND IsLatest = TRUE
            LIMIT 1
        ];

        Lead l = leads[0];
        String recipientName = (l.FirstName != null ? l.FirstName + ' ' : '') + l.LastName;

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(new List<String>{ l.Email });
        email.setSubject('Budgetary Proposal from Inkarp Instruments');
        email.setHtmlBody(
            '<p>Dear ' + recipientName + ',</p>' +
            '<p>Please find attached your estimate from Inkarp Instruments.</p>' +
            '<p>Should you have any questions, feel free to reach out.</p>' +
            '<br/><p>Warm regards,<br/>Inkarp Instruments Team</p>'
        );

        Messaging.EmailFileAttachment attachment = new Messaging.EmailFileAttachment();
        attachment.setFileName(cv.Title + '.pdf');
        attachment.setBody(cv.VersionData);
        attachment.setContentType('application/pdf');
        email.setFileAttachments(new List<Messaging.EmailFileAttachment>{ attachment });

        if (!Test.isRunningTest()) {
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        }
    }
}