@isTest
private class LeadEstimateController_Test {

    @isTest static void testSearchProductsReturnsWrapper() {
        // Create Product and PricebookEntry in standard pricebook
        Product2 p = new Product2(Name = 'LE Test Product', ProductCode = 'LE-001', IsActive = true, GST__c = 18);
        insert p;

        Id stdPbId = LeadEstimateController.getDefaultPricebookId();

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = p.Id,
            UnitPrice = 123.45,
            IsActive = true
        );
        insert pbe;

        Test.startTest();
            List<LeadEstimateController.ProductWrapper> results = LeadEstimateController.searchProducts('LE Test');
        Test.stopTest();

        Assert.isNotNull(results, 'Results should not be null');
        Assert.isTrue(results.size() > 0, 'Should return at least one product');
        boolean found = false;
        for (LeadEstimateController.ProductWrapper w : results) {
            if (w.productId == String.valueOf(p.Id)) {
                found = true;
                Assert.areEqual(p.ProductCode, w.productCode);
                Assert.areEqual(p.Name, w.productName);
                Assert.areEqual(pbe.UnitPrice, w.unitPrice);
                Assert.areEqual(String.valueOf(p.GST__c), String.valueOf(w.gstRate));
            }
        }
        Assert.isTrue(found, 'Inserted product should be present in search results');
    }

    @isTest static void testSaveGetEstimateAndGetLeadForPDF() {
        Lead ld = new Lead(LastName = 'EstLead', Company = 'EstCo', Email = 'test@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        String estimateJson = '{"lines":[{"productId":"p1","quantity":2,"unitPrice":10}]}';

        Test.startTest();
            LeadEstimateController.saveEstimate(ld.Id, estimateJson);
            String stored = LeadEstimateController.getExistingEstimate(ld.Id);
            Map<String, Object> mapPdf = LeadEstimateController.getLeadForPDF(ld.Id);
        Test.stopTest();

        Assert.areEqual(estimateJson, stored, 'Estimate JSON should be saved and retrievable');
        Assert.areEqual(ld.Company, (String)mapPdf.get('company'));
        Assert.areEqual(estimateJson, (String)mapPdf.get('estimateJson'));
    }

    @isTest static void testGenerateAttachPdfAndGetUrlAndSendEmail() {
        Lead ld = new Lead(FirstName='John', LastName = 'Doe', Company = 'PDFCo', Email = 'pdftest@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        // Ensure there is some estimate saved (not required for PDF attach but realistic)
        String estimateJson = '{"lines":[{"productId":"p1","quantity":1,"unitPrice":50}]}';
        update new Lead(Id = ld.Id, Estimate_Json__c = estimateJson);

        Test.startTest();
            // generateAndAttachPDF uses Test.isRunningTest() to create a placeholder blob,
            // so it will create ContentVersion and ContentDocumentLink successfully.
            LeadEstimateController.generateAndAttachPDF(ld.Id);
            Id docId = LeadEstimateController.getEstimatePDFUrl(ld.Id);
            // sendEstimateEmail will not actually send email during tests due to Test.isRunningTest check,
            // but it will perform the retrieval logic and prepare the email - ensure it does not throw.
            LeadEstimateController.sendEstimateEmail(ld.Id);
        Test.stopTest();

        Assert.isNotNull(docId, 'Should return ContentDocumentId for attached estimate PDF');
    }

    // ─────────────────────────────────────────────
    // Error Scenario Test Methods
    // ─────────────────────────────────────────────

    @isTest static void testSaveEstimateWithNullLeadId() {
        Test.startTest();
        try {
            LeadEstimateController.saveEstimate(null, '{"data":"test"}');
            Assert.fail('Should throw AuraHandledException for null leadId');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Invalid parameters provided'), 
                'Error message should mention invalid parameters');
        }
        Test.stopTest();
    }

    @isTest static void testGenerateAndAttachPDFWithNullLeadId() {
        Test.startTest();
        try {
            LeadEstimateController.generateAndAttachPDF(null);
            Assert.fail('Should throw AuraHandledException for null leadId');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Lead ID is required'), 
                'Error message should mention Lead ID is required');
        }
        Test.stopTest();
    }

    @isTest static void testGetExistingEstimateWithNullLeadId() {
        Test.startTest();
        try {
            LeadEstimateController.getExistingEstimate(null);
            Assert.fail('Should throw AuraHandledException for null leadId');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Lead ID is required'), 
                'Error message should mention Lead ID is required');
        }
        Test.stopTest();
    }

    @isTest static void testGetExistingEstimateWithNonExistentLead() {
        // Use a fake Lead ID that doesn't exist
        Id fakeLeadId = '00Q000000000000AAA';
        
        Test.startTest();
        try {
            LeadEstimateController.getExistingEstimate(fakeLeadId);
            Assert.fail('Should throw AuraHandledException for non-existent lead');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Lead not found'), 
                'Error message should mention Lead not found');
        }
        Test.stopTest();
    }

    @isTest static void testGetLeadForPDFWithNonExistentLead() {
        // Use a fake Lead ID that doesn't exist
        Id fakeLeadId = '00Q000000000000AAA';
        
        Test.startTest();
        try {
            LeadEstimateController.getLeadForPDF(fakeLeadId);
            Assert.fail('Should throw AuraHandledException for non-existent lead');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Lead not found'), 
                'Error message should mention Lead not found');
        }
        Test.stopTest();
    }

    @isTest static void testSendEstimateEmailWithNoPDF() {
        // Create lead with email but no attached PDF
        Lead ld = new Lead(LastName = 'NoPDF', Company = 'NoPDFCo', Email = 'nopdf@test.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        Test.startTest();
        try {
            LeadEstimateController.sendEstimateEmail(ld.Id);
            Assert.fail('Should throw AuraHandledException when no PDF is attached');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('No estimate PDF found'), 
                'Error message should mention no estimate PDF found');
        }
        Test.stopTest();
    }

    @isTest static void testSearchProductsWithBlankSearchTerm() {
        Test.startTest();
        List<LeadEstimateController.ProductWrapper> results1 = LeadEstimateController.searchProducts('');
        List<LeadEstimateController.ProductWrapper> results2 = LeadEstimateController.searchProducts('  ');
        List<LeadEstimateController.ProductWrapper> results3 = LeadEstimateController.searchProducts('a'); // less than 2 chars
        Test.stopTest();

        Assert.areEqual(0, results1.size(), 'Empty search term should return empty list');
        Assert.areEqual(0, results2.size(), 'Blank search term should return empty list');
        Assert.areEqual(0, results3.size(), 'Search term less than 2 chars should return empty list');
    }

    @isTest static void testSaveEstimateWithInvalidLeadId() {
        // Create a fake Lead ID that doesn't exist to trigger DML exception
        Id fakeLeadId = '00Q000000000000AAA';

        Test.startTest();
        try {
            LeadEstimateController.saveEstimate(fakeLeadId, '{"test":"data"}');
            Assert.fail('Should throw AuraHandledException for invalid lead ID');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Failed to save estimate'), 
                'Error message should mention failed to save estimate');
        }
        Test.stopTest();
    }
}