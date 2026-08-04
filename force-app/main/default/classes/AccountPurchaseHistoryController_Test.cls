@IsTest
private class AccountPurchaseHistoryController_Test {

    private static void setupTestData() {
        // Create a test pricebook
        Pricebook2 testPb = new Pricebook2(Name = 'Test Price Book', IsActive = true);
        insert testPb;

        // Create Account
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // Create Product
        Product2 prod = new Product2(Name = 'Test Product', Family = 'BrandA', IsActive = true);
        insert prod;

        // Add product to standard pricebook first
        Id stdPricebookId = Test.getStandardPricebookId();
        PricebookEntry stdPbe = new PricebookEntry(
            Product2Id = prod.Id,
            Pricebook2Id = stdPricebookId,
            UnitPrice = 100,
            IsActive = true
        );
        insert stdPbe;

        // Create PricebookEntry for the product in the test pricebook
        PricebookEntry pbe = new PricebookEntry(
            Product2Id = prod.Id,
            Pricebook2Id = testPb.Id,
            UnitPrice = 100,
            IsActive = true
        );
        insert pbe;


        // Create Opportunity Closed Won with PO details
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            AccountId = acc.Id,
            StageName = 'Closed Won',
            CloseDate = Date.today(),
            Won_Against_Competitors__c = 'test',
            Pricebook2Id = testPb.Id,
            PO_Number__c = 'PO-TEST-001',
            PO_Date__c = Date.today(),
            PO_Value__c = 200,
            PO_Received__c = true
        );
        insert opp;

        // Create OLI
        OpportunityLineItem oli = new OpportunityLineItem(
            OpportunityId = opp.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 2,
            UnitPrice = 100
        );
        insert oli;
    }

    @IsTest
    static void test_getPurchaseHistory_returnsData() {
        setupTestData();
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Account' LIMIT 1];
        Test.startTest();
        List<AccountPurchaseHistoryController.PurchaseHistoryItem> listResults =
            AccountPurchaseHistoryController.getPurchaseHistory(acc.Id);
        Test.stopTest();
        Assert.areEqual(1, listResults.size(), 'Should return one purchase history row');
        AccountPurchaseHistoryController.PurchaseHistoryItem row = listResults[0];
        Assert.areEqual('Test Product', row.productName, 'Product name should match');
        Assert.areEqual('BrandA', row.brand, 'Brand should come from Product2.Family');
        Assert.areEqual(2, row.quantity.intValue(), 'Quantity should match');
        Assert.areEqual(Date.today().addDays(90), row.purchaseDate, 'Purchase date should be CloseDate');
    }

    @IsTest
    static void test_getPurchaseHistory_nullAccount() {
        Test.startTest();
        List<AccountPurchaseHistoryController.PurchaseHistoryItem> listResults =
            AccountPurchaseHistoryController.getPurchaseHistory(null);
        Test.stopTest();
        Assert.areEqual(0, listResults.size(), 'Null accountId should return empty list');
    }
}