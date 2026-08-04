@IsTest
private class SalesOrderManagerCtrlTest {
    @TestSetup
    static void setupData() {
        Account acc = new Account(Name = 'Ctrl Test Acc');
        insert acc;

        Id stdPbId = Test.getStandardPricebookId();
        update new Pricebook2(Id = stdPbId, IsActive = true);

        Product2 prod = new Product2(Name = 'Ctrl Product', IsActive = true);
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id    = stdPbId,
            Product2Id      = prod.Id,
            UnitPrice       = 75,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );
        insert pbe;

        // OrderCreationValidation VR checks Quote.Opportunity_Stage__c — Order must trace
        // back to a Closed Won Opportunity through a Quote (QuoteId on Order).
        Opportunity opp = new Opportunity(
                Name                       = 'Ctrl Opp',
                AccountId                  = acc.Id,
                CloseDate                  = Date.today(),
                StageName                  = 'Closed Won',
                Pricebook2Id               = stdPbId,
                CurrencyIsoCode            = 'INR',
                PO_Received__c             = true,
                PO_Number__c               = 'TEST-PO-001',
                PO_Value__c                = 1000,
                PO_Date__c                 = Date.today(),
                Won_Against_Competitors__c = 'Test Competitor'
            );
            insert opp;

        Quote q = new Quote(
            Name              = 'Ctrl Quote',
            OpportunityId     = opp.Id,
            Pricebook2Id      = stdPbId,
            CurrencyIsoCode   = 'INR',
            Quotation_Type__c = 'INR',
            Status            = 'Draft'
        );
        insert q;

        insert new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe.Id,
            Quantity         = 1,
            UnitPrice        = 75
        );

        q.Status = 'Accepted';
        update q;

        Order ord = new Order(
            AccountId        = acc.Id,
            QuoteId          = q.Id,
            Status           = 'Sales Order Setup',
            EffectiveDate    = Date.today(),
            Pricebook2Id     = stdPbId,
            CurrencyIsoCode  = 'INR',
            Exchange_Rate__c = 1,
            ShippingStreet      = '123 Test St',
            ShippingCity        = 'Test City',
            ShippingCountry     = 'India',
            ShippingCountryCode = 'IN',
            ShippingState       = 'Maharashtra',
            ShippingStateCode   = 'MH',
            ShippingPostalCode  = '400001'
        );
        insert ord;

        OrderItem oi = new OrderItem(OrderId = ord.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 75);
        insert oi;
    }

    static Order getOrder() {
        return [SELECT Id FROM Order LIMIT 1];
    }

    static PricebookEntry getPbe() {
        return [SELECT Id FROM PricebookEntry LIMIT 1];
    }

    @IsTest
    static void testControllerGetters() {
        Order ord = getOrder();
        Test.startTest();
        List<SalesOrderManagerService.TabConfigDTO> tabs = SalesOrderManagerCtrl.getTabConfigs();
        List<Order> hdr = SalesOrderManagerCtrl.getSalesOrder(ord.Id);
        List<OrderItem> items = SalesOrderManagerCtrl.getOrderItems(ord.Id);
        SalesOrderManagerService.ApprovalStateDTO dto = SalesOrderManagerCtrl.getApprovalState(ord.Id);
        Test.stopTest();
        Assert.isNotNull(tabs, 'Tabs not null');
        Assert.areEqual(1, hdr.size(), 'Order wrapper returns single item list');
        Assert.isTrue(items.size() >= 1, 'Should have at least one item');
        Assert.isNotNull(dto, 'Approval dto not null');
    }

    @IsTest
    static void testControllerSaves() {
        Order ord = getOrder();
        PricebookEntry pbe = getPbe();

        OrderItem existingOi = [SELECT Id FROM OrderItem WHERE OrderId = :ord.Id LIMIT 1];
        String fJson = '{"Description":"Ctrl Updated"}';
        String itemsJson = '[{"Id":"' + existingOi.Id + '","OrderId":"' + ord.Id + '","PricebookEntryId":"' + pbe.Id + '","Quantity":2,"UnitPrice":25}]';

        Test.startTest();
        List<Order> out1 = SalesOrderManagerCtrl.saveOrderFields(ord.Id, fJson);
        List<OrderItem> out2 = SalesOrderManagerCtrl.saveOrderItems(itemsJson);
        Test.stopTest();

        Assert.areEqual(1, out1.size(), 'One order updated');
        Assert.areEqual(1, out2.size(), 'One item updated');
        Order re = [SELECT Description FROM Order WHERE Id = :ord.Id];
        Assert.areEqual('Ctrl Updated', re.Description);
    }

    @IsTest
    static void testControllerFieldConfigsNoThrow() {
        Test.startTest();
        List<SalesOrderManagerService.TabConfigDTO> tabs = SalesOrderManagerCtrl.getTabConfigs();
        if (!tabs.isEmpty()) {
            List<SalesOrderManagerService.FieldConfigDTO> fields = SalesOrderManagerCtrl.getFieldConfigs(tabs[0].tabKey);
            Assert.isNotNull(fields, 'Fields list not null');
        }
        Test.stopTest();
    }

    @IsTest
    static void testControllerGetBomFieldSetColumns() {
        Test.startTest();
        List<SalesOrderManagerService.ColumnDTO> cols = SalesOrderManagerCtrl.getBomFieldSetColumns();
        Test.stopTest();
        Assert.isNotNull(cols, 'getBomFieldSetColumns should return non-null');
    }

    @IsTest
    static void testControllerGetFocItems() {
        Order ord = getOrder();
        Test.startTest();
        List<Free_Of_Cost_Supplies__c> focs = SalesOrderManagerCtrl.getFocItems(ord.Id);
        Test.stopTest();
        Assert.isNotNull(focs, 'getFocItems should return non-null list');
    }

    @IsTest
    static void testControllerStampFocSalesOrder() {
        Order ord = getOrder();
        Test.startTest();
        Integer result = SalesOrderManagerCtrl.stampFocSalesOrder(ord.Id);
        Test.stopTest();
        Assert.isNotNull(result, 'stampFocSalesOrder should return non-null');
    }
    @IsTest
static void testControllerGetSalesOrderNullSafe() {
    Test.startTest();
    List<Order> result = SalesOrderManagerCtrl.getSalesOrder(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return empty list for null Id');
    Assert.areEqual(0, result.size(), 'Should return empty list for null Id');
}

@IsTest
static void testControllerGetOrderItemsNullSafe() {
    Test.startTest();
    List<OrderItem> result = SalesOrderManagerCtrl.getOrderItems(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return empty list for null Id');
}

@IsTest
static void testControllerSaveOrderFieldsThrows() {
    Order ord = getOrder();
    Test.startTest();
    try {
        SalesOrderManagerCtrl.saveOrderFields(ord.Id, '{invalid json}');
        Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
        Assert.isNotNull(e.getMessage());
    }
    Test.stopTest();
}

@IsTest
static void testControllerSaveOrderItemsThrows() {
    Test.startTest();
    try {
        SalesOrderManagerCtrl.saveOrderItems('{invalid json}');
        Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
        Assert.isNotNull(e.getMessage());
    }
    Test.stopTest();
}

@IsTest
static void testControllerGetApprovalStateNullSafe() {
    Test.startTest();
    SalesOrderManagerService.ApprovalStateDTO result = SalesOrderManagerCtrl.getApprovalState(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return DTO even for null Id');
}

@IsTest
static void testControllerGetFocItemsNullSafe() {
    Test.startTest();
    List<Free_Of_Cost_Supplies__c> result = SalesOrderManagerCtrl.getFocItems(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return empty list for null Id');
}

@IsTest
static void testControllerStampFocSalesOrderNullSafe() {
    Test.startTest();
    Integer result = SalesOrderManagerCtrl.stampFocSalesOrder(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Should not throw for null Id');
}

@IsTest
static void testControllerGetFieldConfigsNullSafe() {
    Test.startTest();
    List<SalesOrderManagerService.FieldConfigDTO> result = SalesOrderManagerCtrl.getFieldConfigs(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return empty list for null tabKey');
}

// ─── getPrimaryContact ────────────────────────────────────────────────────

@IsTest
static void testControllerGetPrimaryContactNull() {
    Test.startTest();
    Map<String, String> result = SalesOrderManagerCtrl.getPrimaryContact(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Null id returns non-null empty map');
    Assert.areEqual(0, result.size(), 'Null id returns empty map');
}

@IsTest
static void testControllerGetPrimaryContactNoPrimaryRole() {
    // Opportunity exists but has no primary OpportunityContactRole — service returns empty map, no exception
    Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
    Test.startTest();
    Map<String, String> result = SalesOrderManagerCtrl.getPrimaryContact(opp.Id);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return non-null map when no primary contact exists');
    Assert.areEqual(0, result.size(), 'Should return empty map when no primary contact exists');
}

@IsTest
static void testControllerGetPrimaryContactWithRole() {
    Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
    Account acc     = [SELECT Id FROM Account LIMIT 1];
    Contact con = new Contact(
        LastName   = 'Ctrl POC',
        Department = 'Operations',
        AccountId  = acc.Id,
        Email      = 'ctrlpoc@test.inkarp.com'
    );
    insert con;
    insert new OpportunityContactRole(
        OpportunityId = opp.Id,
        ContactId     = con.Id,
        IsPrimary     = true,
        Role          = 'Decision Maker'
    );
    Test.startTest();
    Map<String, String> result = SalesOrderManagerCtrl.getPrimaryContact(opp.Id);
    Test.stopTest();
    Assert.isNotNull(result, 'Should not be null');
    Assert.areEqual(con.Id, result.get('Id'), 'Contact Id should match');
    Assert.areEqual('Operations', result.get('Department'), 'Department should match');
}

// ─── getOwnerFields ───────────────────────────────────────────────────────

@IsTest
static void testControllerGetOwnerFieldsNull() {
    Test.startTest();
    Map<String, String> result = SalesOrderManagerCtrl.getOwnerFields(null);
    Test.stopTest();
    Assert.isNotNull(result, 'Null id returns non-null map');
    Assert.areEqual(0, result.size(), 'Null id returns empty map');
}

@IsTest
static void testControllerGetOwnerFieldsValid() {
    Test.startTest();
    Map<String, String> result = SalesOrderManagerCtrl.getOwnerFields(UserInfo.getUserId());
    Test.stopTest();
    Assert.isNotNull(result, 'Valid user id returns non-null map');
    Assert.isTrue(result.containsKey('Branch__c'), 'Should contain Branch__c key');
    Assert.isTrue(result.containsKey('Region__c'), 'Should contain Region__c key');
}

// ─── savePOCContactFields ─────────────────────────────────────────────────

@IsTest
static void testControllerSavePOCContactFieldsNullInputs() {
    Account acc = [SELECT Id FROM Account LIMIT 1];
    Contact con = new Contact(LastName = 'POC Null Ctrl', AccountId = acc.Id);
    insert con;
    Test.startTest();
    Contact r1 = SalesOrderManagerCtrl.savePOCContactFields(null, '{"Department":"Test"}');
    Contact r2 = SalesOrderManagerCtrl.savePOCContactFields(con.Id, '');
    Test.stopTest();
    Assert.isNull(r1, 'Null contactId returns null');
    Assert.isNull(r2, 'Blank json returns null');
}

@IsTest
static void testControllerSavePOCContactFieldsUpdate() {
    Account acc = [SELECT Id FROM Account LIMIT 1];
    Contact con = new Contact(LastName = 'POC Ctrl Update', AccountId = acc.Id);
    insert con;
    String payload = '{"Department":"Operations","Title":"Lead","DoNotCall":true}';
    Test.startTest();
    Contact result = SalesOrderManagerCtrl.savePOCContactFields(con.Id, payload);
    Test.stopTest();
    Assert.isNotNull(result, 'Should return updated contact');
    Contact reloaded = [SELECT Department, Title, DoNotCall FROM Contact WHERE Id = :con.Id];
    Assert.areEqual('Operations', reloaded.Department, 'Department should be updated');
    Assert.areEqual('Lead', reloaded.Title, 'Title should be updated');
    Assert.areEqual(true, reloaded.DoNotCall, 'DoNotCall should be updated');
}

// ─── getInstallationFiles ─────────────────────────────────────────────────

// @IsTest
// static void testControllerGetInstallationFilesNullAndEmpty() {
//     Test.startTest();
//     List<Map<String, String>> r1 = SalesOrderManagerCtrl.getInstallationFiles(null);
//     List<Map<String, String>> r2 = SalesOrderManagerCtrl.getInstallationFiles(new List<Id>());
//     Test.stopTest();
//     Assert.isNotNull(r1, 'Null returns non-null empty list');
//     Assert.areEqual(0, r1.size(), 'Null returns empty list');
//     Assert.isNotNull(r2, 'Empty list returns non-null empty list');
//     Assert.areEqual(0, r2.size(), 'Empty list returns empty');
// }

@IsTest
static void testControllerGetInstallationFilesNoFiles() {
    Order ord = getOrder();
    OrderItem oi = [SELECT Id FROM OrderItem WHERE OrderId = :ord.Id LIMIT 1];
    Test.startTest();
    List<Map<String, String>> result = SalesOrderManagerCtrl.getInstallationFiles(new List<Id>{ oi.Id });
    Test.stopTest();
    Assert.isNotNull(result, 'Should return non-null list');
    Assert.areEqual(0, result.size(), 'No files when no ContentDocumentLinks exist');
}

@IsTest
static void testControllerSavePOCContactFieldsInvalidJson() {
    Account acc = [SELECT Id FROM Account LIMIT 1];
    Contact con = new Contact(LastName = 'POC Ctrl Invalid', AccountId = acc.Id);
    insert con;
    Test.startTest();
    try {
        SalesOrderManagerCtrl.savePOCContactFields(con.Id, '{not valid json}');
        Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
        Assert.isNotNull(e.getMessage());
    }
    Test.stopTest();
}

@IsTest
static void testControllerGetInstallationFilesWithFile() {
    Order ord = getOrder();
    OrderItem oi = [SELECT Id FROM OrderItem WHERE OrderId = :ord.Id LIMIT 1];

    ContentVersion cv = new ContentVersion(
        Title          = 'Test Installation File',
        PathOnClient   = 'install.pdf',
        VersionData    = Blob.valueOf('mock pdf content'),
        IsMajorVersion = true
    );
    insert cv;

    Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;

    ContentDocumentLink cdl = new ContentDocumentLink(
        ContentDocumentId = docId,
        LinkedEntityId    = oi.Id,
        ShareType         = 'V'
    );
    insert cdl;

    Test.startTest();
    List<Map<String, String>> result = SalesOrderManagerCtrl.getInstallationFiles(new List<Id>{ oi.Id });
    Test.stopTest();

    Assert.isNotNull(result, 'Should return non-null list');
    Assert.areEqual(1, result.size(), 'Should return one file entry');
    Assert.areEqual(String.valueOf(docId), result[0].get('id'), 'ContentDocumentId should match');
    Assert.areEqual(String.valueOf(oi.Id), result[0].get('itemId'), 'LinkedEntityId should match');
    Assert.areEqual('Test Installation File', result[0].get('title'), 'Title should match');
}
}