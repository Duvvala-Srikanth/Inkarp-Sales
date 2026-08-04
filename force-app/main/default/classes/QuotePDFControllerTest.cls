@isTest
private class QuotePDFControllerTest {

    private static Quote createBaseQuote(String suffix, Boolean withContactEmail, Boolean withJsonData) {
        Account acc = new Account(Name = 'QPDF Acc ' + suffix);
        insert acc;

        Contact con = new Contact(
            LastName = 'QPDF Contact ' + suffix,
            AccountId = acc.Id,
            Email = withContactEmail ? ('qpdf+' + suffix + '@example.com') : null
        );
        insert con;

        Opportunity opp = new Opportunity(
            Name = 'QPDF Opp ' + suffix,
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospecting',
            AccountId = acc.Id,
            OwnerId = UserInfo.getUserId()
        );
        insert opp;

        Id stdPbId = Test.getStandardPricebookId();
        Product2 prod = new Product2(
            Name = 'QPDF Product ' + suffix,
            IsActive = true,
            ProductCode = 'QPDF-' + suffix,
            Description = '<p style="font-family: Arial; font-size:12px;">Desc</p>',
            Product_Specifications__c = '<p style="font-family: Arial; font-size:12px;">Spec</p>',
            Product_Image__c = '<p><img src="https://example.com/p.png" /></p>'
        );
        insert prod;

        insert new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = prod.Id,
            UnitPrice = 100,
            IsActive = true
        );

        opp.Pricebook2Id = stdPbId;
        update opp;

        Quote q = new Quote(
            Name = 'QPDF Quote ' + suffix,
            OpportunityId = opp.Id,
            ContactId = con.Id,
            Pricebook2Id = stdPbId,
            Status = 'Draft',
            OwnerId = UserInfo.getUserId(),
            CurrencyIsoCode = 'INR'
        );

        if (withJsonData) {
            q.Quote_FOC__c = JSON.serialize(new List<Object>{
                new Map<String, Object>{
                    'includeInQuote' => true,
                    'inkarpFOC' => true,
                    'productId' => prod.Id,
                    'quantity' => 2,
                    'valueInclGst' => 220
                },
                new Map<String, Object>{
                    'includeInQuote' => false,
                    'productCode' => 'QPDF-' + suffix,
                    'quantity' => 1,
                    'valueInclGst' => 100
                }
            });
            q.Optional_Products__c = JSON.serialize(new List<Object>{
                new Map<String, Object>{
                    'includeInQuote' => true,
                    'productId' => prod.Id,
                    'quantity' => 3,
                    'unitPrice' => 50
                },
                new Map<String, Object>{
                    'includeInQuote' => false,
                    'productCode' => 'QPDF-' + suffix,
                    'quantity' => 5,
                    'unitPrice' => 10
                }
            });
        }

        insert q;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = q.Id,
            PricebookEntryId = [
                SELECT Id
                FROM PricebookEntry
                WHERE Pricebook2Id = :stdPbId AND Product2Id = :prod.Id
                LIMIT 1
            ].Id,
            Quantity = 2,
            UnitPrice = 100,
            Description = 'QLI Desc'
        );
        insert qli;

        return q;
    }

    @isTest static void testGetPDFBlobAndFormattedCurrency() {
        // Setup Account / Opportunity / Quote
        Account acc = new Account(Name = 'TDF Acc ' + Datetime.now().getTime());
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'QuotePDF Opp',
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospecting',
            AccountId = acc.Id,
            OwnerId = UserInfo.getUserId()
        );
        insert opp;

        Quote q = new Quote(
            Name = 'TQPDF Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = null,
            Status = 'Draft',
            OwnerId = UserInfo.getUserId()
        );
        insert q;

        // Set current page parameter expected by constructor
        PageReference pr = new PageReference('/apex/dummy');
        pr.getParameters().put('recId', String.valueOf(q.Id));
        Test.setCurrentPage(pr);

        // Instantiate controller (constructor reads Quote and builds wrapper)
        QuotePDFController controller = new QuotePDFController();

        // getFormattedCurrency
        String formatted = controller.getFormattedCurrency(Decimal.valueOf('1234.5'), 'INR');
        System.assert(String.isNotBlank(formatted), 'Formatted currency should not be blank');
        System.assert(formatted.contains('INR'), 'Currency code should be appended');

        // getPDFBlob - in test context uses test branch and returns dummy blob
        Blob b = QuotePDFController.getPDFBlob(String.valueOf(q.Id), '/apex/unusedVF');
        System.assertNotEquals(null, b, 'getPDFBlob should return a blob in test mode');
        System.assert(b.size() > 0, 'Returned blob should have content');
    }

    @isTest static void testConstructor_withJsonAndLineItems_coversParsing() {
        String suffix = String.valueOf(Datetime.now().getTime());
        Quote q = createBaseQuote(suffix, true, true);

        PageReference pr = new PageReference('/apex/dummy');
        pr.getParameters().put('recId', String.valueOf(q.Id));
        Test.setCurrentPage(pr);

        Test.startTest();
        QuotePDFController controller = new QuotePDFController();
        Test.stopTest();

        System.assertNotEquals(null, controller.objwrap, 'Wrapper should be initialized');
        System.assert(controller.objwrap.listOLI.size() > 0, 'Should include quote line items');
        System.assertEquals(1, controller.objwrap.listFOC.size(), 'Should include only FOC rows marked includeInQuote=true');
        System.assertEquals(1, controller.objwrap.listOptional.size(), 'Should include only optional rows marked includeInQuote=true');
        System.assert(controller.objwrap.cleanDescriptions.size() > 0, 'Description cleaning map should be populated');
        System.assert(controller.objwrap.cleanSpecifications.size() > 0, 'Specification cleaning map should be populated');
        System.assertNotEquals(null, controller.versionlabel, 'Version label should be set');
        System.assert(controller.versionlabel.startsWith('V-'), 'Version label should use V- prefix');
    }

    @isTest static void testGetFormattedCurrency_nullInputs_returnsEmpty() {
        String suffix = String.valueOf(Datetime.now().getTime());
        Quote q = createBaseQuote(suffix, true, false);

        PageReference pr = new PageReference('/apex/dummy');
        pr.getParameters().put('recId', String.valueOf(q.Id));
        Test.setCurrentPage(pr);

        QuotePDFController controller = new QuotePDFController();
        System.assertEquals('', controller.getFormattedCurrency(null, 'INR'));
        System.assertEquals('', controller.getFormattedCurrency(10, null));
    }

    @isTest static void testInsertAttachment_createsContentDocumentLink() {
        // Setup Account / Opportunity / Quote
        Account acc = new Account(Name = 'TDF Acc ' + Datetime.now().getTime());
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'QPDF Opp 2',
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospecting',
            AccountId = acc.Id,
            OwnerId = UserInfo.getUserId()
        );
        insert opp;

        Quote q = new Quote(
            Name = 'TQPDF Quote 2',
            OpportunityId = opp.Id,
            Status = 'Draft',
            OwnerId = UserInfo.getUserId()
        );
        insert q;

        // Create a simple blob to act as PDF body
        Blob pdfBody = Blob.valueOf('PDF-DUMMY');

        // Call insertAttachment and verify ContentDocument/Link created
        Test.startTest();
        QuotePDFController.WrapperClass wrap = QuotePDFController.insertAttachment(String.valueOf(q.Id), pdfBody, 'TQPDF');
        Test.stopTest();

        // Validate returned wrapper
        System.assertNotEquals(null, wrap, 'Wrapper must be returned');
        System.assertNotEquals(null, wrap.contentDocumentId, 'ContentDocumentId should be set');

        // Verify there's at least one ContentDocumentLink for this quote
        List<ContentDocumentLink> links = [SELECT Id, ContentDocumentId, LinkedEntityId FROM ContentDocumentLink WHERE LinkedEntityId = :q.Id];
        System.assert(links.size() > 0, 'A ContentDocumentLink should exist for the quote');
    }

    @isTest static void testSaveQuotePDF_success() {
        String suffix = String.valueOf(Datetime.now().getTime());
        Quote q = createBaseQuote(suffix, true, false);

        Test.startTest();
       String result = QuotePDFController.saveQuotePDF(String.valueOf(q.Id)).message;
        Test.stopTest();

        System.assertEquals('Quote PDF saved successfully.', result, 'Success path should return the success message');
    }

    @isTest static void testSaveQuotePDF_blankAndErrorPaths() {
        Test.startTest();
        String blankResult = QuotePDFController.saveQuotePDF('').message;
        String nullResult  = QuotePDFController.saveQuotePDF(null).message;
        Test.stopTest();

        System.assertEquals(null, blankResult, 'Blank id should return null response');
        System.assertEquals(null, nullResult, 'Null id should return null response');
    }

    @isTest static void testGetQuoteStatus_andSaveQuotePDF_noContactEmail() {
        String suffix = String.valueOf(Datetime.now().getTime());
        Quote q = createBaseQuote(suffix, false, false);

        Test.startTest();
        Quote statusQuote = QuotePDFController.getQuoteStatus(String.valueOf(q.Id));
        String result = QuotePDFController.saveQuotePDF(String.valueOf(q.Id)).message;
        Test.stopTest();

        System.assertEquals(q.Id, statusQuote.Id, 'getQuoteStatus should return quote');
        System.assertEquals('Quote PDF saved successfully.', result, 'saveQuotePDF saves regardless of contact email');
    }

    @isTest static void testConstructor_withPlaceOfSupplyAndNonInr() {
        // Covers: line 34/40 (Place_of_Supply__c non-null branch) + lines 123-139 (non-INR currency block)
        String suffix = String.valueOf(Datetime.now().getTime());
        Account acc = new Account(Name = 'QPDF NonINR ' + suffix);
        insert acc;
        Opportunity opp = new Opportunity(
            Name = 'QPDF NonINR Opp ' + suffix,
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospecting',
            AccountId = acc.Id,
            OwnerId   = UserInfo.getUserId()
        );
        insert opp;
        // USD quote so CurrencyIsoCode != 'INR' to trigger exchange rate block
        Quote q = new Quote(
            Name             = 'QPDF NonINR Quote ' + suffix,
            OpportunityId    = opp.Id,
            Status           = 'Draft',
            OwnerId          = UserInfo.getUserId(),
            CurrencyIsoCode  = 'USD',
            Place_of_Supply__c = 'Hyderabad'   // non-null → covers line 34
        );
        insert q;

        PageReference pr = new PageReference('/apex/dummy');
        pr.getParameters().put('recId', String.valueOf(q.Id));
        Test.setCurrentPage(pr);

        Test.startTest();
        QuotePDFController ctrl = new QuotePDFController();
        Test.stopTest();

        System.assertNotEquals(null, ctrl.objwrap, 'Wrapper should be initialized');
    }

    @isTest static void testConstructor_withDbFocRecords() {
        // Covers lines 160-181: FOC fallback path when Quote_FOC__c JSON is blank
        // but Free_Of_Cost_Supplies__c records exist in DB
        String suffix = String.valueOf(Datetime.now().getTime());
        Quote q = createBaseQuote(suffix, true, false); // withJsonData=false → Quote_FOC__c blank

        // Vendor Account with Product_Owner__c (required by FOC validation rule)
        Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                            .get('Vendor').getRecordTypeId();
        Account vendor = new Account(
            Name             = 'FOC Vendor ' + suffix,
            RecordTypeId     = vendorRtId,
            Product_Owner__c = UserInfo.getUserId()
        );
        insert vendor;

        Product2 prod = new Product2(
            Name                = 'FOC Product ' + suffix,
            IsActive            = true,
            Vendor_Principal__c = vendor.Id
        );
        insert prod;

        User mgr = createManagerUser();
        update new User(Id = UserInfo.getUserId(), ManagerId = mgr.Id);

        Free_Of_Cost_Supplies__c foc = new Free_Of_Cost_Supplies__c(
            Quote__c                     = q.Id,
            Product__c                   = prod.Id,
            Quantity__c                  = 1,
            Value__c                     = 100,
            Include_FOC_Item_in_Quote__c = true
        );
        insert foc;

        PageReference pr = new PageReference('/apex/dummy');
        pr.getParameters().put('recId', String.valueOf(q.Id));
        Test.setCurrentPage(pr);

        Test.startTest();
        QuotePDFController ctrl = new QuotePDFController();
        Test.stopTest();

        System.assertNotEquals(null, ctrl.objwrap, 'Wrapper should be initialized');
        System.assert(ctrl.objwrap.listFOC.size() >= 1, 'FOC items should be loaded from DB');
    }
    private static User createManagerUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User mgr = new User(
            ProfileId        = p.Id,
            FirstName        = 'Test',
            LastName         = 'Manager',
            Email            = 'test.so.mgr@example.com',
            Username         = 'test.so.mgr' + Datetime.now().getTime() + '@example.com',
            Alias            = 'tsmgr',
            TimeZoneSidKey   = 'America/Los_Angeles',
            LocaleSidKey     = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert mgr;
        return mgr;
    }
}