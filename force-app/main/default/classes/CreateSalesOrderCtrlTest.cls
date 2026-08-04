@isTest
private class CreateSalesOrderCtrlTest {

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // OrderCreationValidation VR requires Quote.Opportunity_Stage__c = 'Closed Won'.
        // That formula resolves to TEXT(Opportunity.StageName), so Opportunity must be 'Closed Won'.
        // Block_Closed_Won_if_PO_incomplete and Required_Fields_For_Closed_Won_Stage VRs
        // enforce the additional fields below.
        Opportunity opp = new Opportunity(
            Name                       = 'Test Opp',
            AccountId                  = acc.Id,
            StageName                  = 'Closed Won',
            CloseDate                  = Date.today(),
            PO_Received__c             = true,
            PO_Number__c               = 'TEST-PO-001',
            PO_Value__c                = 1000,
            PO_Date__c                 = Date.today(),
            Won_Against_Competitors__c = 'Test Competitor'
        );
        insert opp;

        Quote q = new Quote(
            Name           = 'Test Quote',
            OpportunityId  = opp.Id,
            ExpirationDate = Date.today().addDays(30)
        );
        insert q;
        q.Status = 'Accepted';
        update q;
    }

    @isTest
    static void testCreateSuccess() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Quote   q   = [SELECT Id FROM Quote   LIMIT 1];
        Test.startTest();
        CreateSalesOrderCtrl.SalesOrderResult res =
            CreateSalesOrderCtrl.createSalesOrder(acc.Id, q.Id, 'SO-001', true, Date.today().addDays(30));
        Test.stopTest();
        System.assertNotEquals(null, res.orderId, 'Order should be created');
        System.assertEquals(null, res.error, 'No error expected');
        Order o = [SELECT Status, EffectiveDate, Sale_Order__c, Multi_Brand_SO__c FROM Order WHERE Id = :res.orderId];
        System.assertEquals('Sales Order Setup', o.Status);
        System.assertEquals(Date.today(), o.EffectiveDate);
        System.assertEquals('SO-001', o.Sale_Order__c);
        System.assertEquals(true, o.Multi_Brand_SO__c);
    }

    @isTest
    static void testCreateWithMultiBrandFalse() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Quote   q   = [SELECT Id FROM Quote   LIMIT 1];
        Test.startTest();
        CreateSalesOrderCtrl.SalesOrderResult res =
            CreateSalesOrderCtrl.createSalesOrder(acc.Id, q.Id, 'SO-002', false, null);
        Test.stopTest();
        System.assertNotEquals(null, res.orderId, 'Order should be created');
        Order o = [SELECT Multi_Brand_SO__c FROM Order WHERE Id = :res.orderId];
        System.assertEquals(false, o.Multi_Brand_SO__c);
    }

    @isTest
    static void testMissingAccount() {
        Test.startTest();
        CreateSalesOrderCtrl.SalesOrderResult res =
            CreateSalesOrderCtrl.createSalesOrder(null, null, null, false, null); //NOPMD
        Test.stopTest();
        System.assertNotEquals(null, res.error, 'Error expected when account is null');
        System.assertEquals(null, res.orderId, 'No order should be created');
    }

    @isTest
    static void testSearchQuotesWithTerm() {
        Test.startTest();
        List<CreateSalesOrderCtrl.QuoteWrapper> results =
            CreateSalesOrderCtrl.searchQuotes('Test');
        Test.stopTest();
        System.assertNotEquals(null, results, 'Results should not be null');
        System.assertEquals(1, results.size(), 'Should find 1 matching quote');
        System.assertNotEquals(null, results[0].id, 'Quote id should not be null');
        System.assertNotEquals(null, results[0].name, 'Quote name should not be null');
        System.assertNotEquals(null, results[0].quoteNumber, 'Quote number should not be null');
        System.assertEquals('Test Account', results[0].accountName, 'Account name should match');
    }

    @isTest
    static void testSearchQuotesNoMatch() {
        Test.startTest();
        List<CreateSalesOrderCtrl.QuoteWrapper> results =
            CreateSalesOrderCtrl.searchQuotes('ZZZ_NO_MATCH_XYZ');
        Test.stopTest();
        System.assertNotEquals(null, results, 'Results should not be null');
        System.assertEquals(0, results.size(), 'Should find no matching quotes');
    }

    @isTest
    static void testSearchQuotesBlankTerm() {
        Test.startTest();
        List<CreateSalesOrderCtrl.QuoteWrapper> results =
            CreateSalesOrderCtrl.searchQuotes('');
        Test.stopTest();
        // Blank term produces LIKE '' which matches only empty strings — no results expected
        System.assertNotEquals(null, results, 'Results should not be null');
        System.assertEquals(0, results.size(), 'Blank term returns no results');
    }

    @isTest
    static void testSearchQuotesNullTerm() {
        Test.startTest();
        List<CreateSalesOrderCtrl.QuoteWrapper> results =
            CreateSalesOrderCtrl.searchQuotes(null);
        Test.stopTest();
        // Null term treated same as blank — LIKE '' matches no non-empty quote names
        System.assertNotEquals(null, results, 'Results should not be null');
        System.assertEquals(0, results.size(), 'Null term returns no results');
    }

    @isTest
    static void testSalesOrderInputWrapper() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Quote   q   = [SELECT Id FROM Quote   LIMIT 1];

        CreateSalesOrderCtrl.SalesOrderInput input = new CreateSalesOrderCtrl.SalesOrderInput();
        input.accountId            = acc.Id;
        input.quoteId              = q.Id;
        input.expectedDeliveryDate = Date.today().addDays(7);

        System.assertEquals(acc.Id,                  input.accountId);
        System.assertEquals(q.Id,                    input.quoteId);
        System.assertEquals(Date.today().addDays(7), input.expectedDeliveryDate);
    }
}