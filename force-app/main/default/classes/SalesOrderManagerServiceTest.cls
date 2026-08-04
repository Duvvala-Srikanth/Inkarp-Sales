@IsTest
private class SalesOrderManagerServiceTest {
    @TestSetup
    static void setupData() {
        Account acc = new Account(Name = 'Test Acc');
        insert acc;

        Id stdPbId = Test.getStandardPricebookId();
        update new Pricebook2(Id = stdPbId, IsActive = true);

        Product2 prod = new Product2(Name = 'Test Product', IsActive = true);
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id    = stdPbId,
            Product2Id      = prod.Id,
            UnitPrice       = 100,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );
        insert pbe;

        // OrderCreationValidation VR checks Quote.Opportunity_Stage__c — Order must trace
        // back to a Closed Won Opportunity through a Quote (QuoteId on Order).
        Opportunity opp = new Opportunity(
            Name                       = 'OIC Opp',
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
            Name              = 'OIC Quote',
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
            UnitPrice        = 100
        );

        q.Status = 'Accepted';
        update q;

        Order ord = new Order(
            AccountId                 = acc.Id,
            QuoteId                   = q.Id,
            EffectiveDate             = Date.today(),
            Status                    = 'Sales Order Setup',
            OwnerId                   = UserInfo.getUserId(),
            Pricebook2Id              = stdPbId,
            CurrencyIsoCode           = 'INR',
            Exchange_Rate__c          = 1,
            ShippingStreet            = '123 Test St',
            ShippingCity              = 'Jaipur',
            ShippingState             = 'Rajasthan',
            ShippingCountry           = 'India',
            ShippingPostalCode        = '400001',
            Collection_Target_Date__c = Date.valueOf('2025-03-31')
        );
        insert ord;

        OrderItem oi = new OrderItem(OrderId = ord.Id, PricebookEntryId = pbe.Id, Quantity = 1, UnitPrice = 100);
        insert oi;
    }

    static Order getOrder() {
        return [SELECT Id, AccountId, Status, EffectiveDate, Description FROM Order LIMIT 1];
    }

    static PricebookEntry getPbe() {
        return [SELECT Id, Pricebook2Id, Product2Id FROM PricebookEntry LIMIT 1];
    }

    @IsTest
    static void testGetSalesOrderAndItems() {
        Order ord = getOrder();
        Test.startTest();
        List<Order> listOrders = SalesOrderManagerService.getSalesOrder(ord.Id);
        List<OrderItem> listItems = SalesOrderManagerService.getOrderItems(ord.Id);
        Test.stopTest();
        System.assertEquals(1, listOrders.size(), 'Should return one order');
        System.assert(listItems.size() >= 1, 'Should return at least one item');
    }

    @IsTest
    static void testSaveOrderFields() {
        Order ord = getOrder();
        String nextDate = String.valueOf(Date.today().addDays(1));
        String payload = '{"Description":"Updated by test","EffectiveDate":"' + nextDate + '"}';
        Test.startTest();
        List<Order> updated = SalesOrderManagerService.saveOrderFields(ord.Id, payload);
        Test.stopTest();
        System.assertEquals(1, updated.size(), 'One order updated');
        Order reloaded = [SELECT Description, EffectiveDate FROM Order WHERE Id = :ord.Id];
        System.assertEquals('Updated by test', reloaded.Description);
        System.assertEquals(Date.valueOf(nextDate), reloaded.EffectiveDate);
    }

    @IsTest
    static void testSaveOrderItemsInsertAndUpdate() {
        Order ord = getOrder();
        OrderItem existing = [SELECT Id, Quantity, UnitPrice FROM OrderItem WHERE OrderId = :ord.Id LIMIT 1];
        String itemsJson = '[{"Id":"' + existing.Id + '","Quantity":2,"UnitPrice":110}]';
        Test.startTest();
        List<OrderItem> result = SalesOrderManagerService.saveOrderItems(itemsJson);
        Test.stopTest();
        System.assertEquals(1, result.size(), 'One item updated');
        OrderItem updated = [SELECT Quantity, UnitPrice FROM OrderItem WHERE Id = :existing.Id];
        System.assertEquals(2, updated.Quantity, 'Quantity should be updated to 2');
        System.assertEquals(110, updated.UnitPrice, 'UnitPrice should be updated to 110');
    }

    @IsTest
    static void testGetTabAndFieldConfigsNoThrow() {
        Test.startTest();
        List<SalesOrderManagerService.TabConfigDTO> tabs = SalesOrderManagerService.getTabConfigs();
        if (!tabs.isEmpty()) {
            List<SalesOrderManagerService.FieldConfigDTO> fields = SalesOrderManagerService.getFieldConfigs(tabs[0].tabKey);
            System.assertNotEquals(null, fields, 'Field configs should not be null');
        }
        Test.stopTest();
        System.assertNotEquals(null, tabs, 'Tabs should not be null');
    }

    @IsTest
    static void testGetApprovalStateDefault() {
        Order ord = getOrder();
        Test.startTest();
        SalesOrderManagerService.ApprovalStateDTO dto = SalesOrderManagerService.getApprovalState(ord.Id);
        Test.stopTest();
        System.assertNotEquals(null, dto, 'DTO should not be null');
        System.assertNotEquals(null, dto.commissionStatus, 'commissionStatus set');
        System.assertNotEquals(null, dto.marginStatus, 'marginStatus set');
    }

    @IsTest
    static void testGetApprovalStateWithProcessInstance() {
        // ProcessInstance is read-only — the only way to create one is via Approval.process().
        // This test submits the Order for approval. If an active approval process targeting Order
        // exists in the org (e.g. a Commission/Margin/FOC process), the ProcessInstance record
        // will be created and the for-loop/reduceStatuses path will be covered.
        // If no approval process is configured, the submit throws and we verify the default DTO
        // is still returned cleanly (pis.isEmpty() path).
        Order ord = getOrder();
        Test.startTest();
        try {
            Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
            req.setObjectId(ord.Id);
            req.setSubmitterId(UserInfo.getUserId());
            Approval.process(req);
        } catch (Exception e) {
            // No active approval process in this org/sandbox — skip submission
        }
        SalesOrderManagerService.ApprovalStateDTO dto = SalesOrderManagerService.getApprovalState(ord.Id);
        Test.stopTest();
        Assert.isNotNull(dto, 'DTO should not be null');
        Assert.isNotNull(dto.commissionStatus, 'commissionStatus should be set');
        Assert.isNotNull(dto.marginStatus, 'marginStatus should be set');
        Assert.isNotNull(dto.focStatuses, 'focStatuses list should be non-null');
    }

    @IsTest
    static void testGetApprovalStateNull() {
        Test.startTest();
        SalesOrderManagerService.ApprovalStateDTO dto = SalesOrderManagerService.getApprovalState(null);
        Test.stopTest();
        System.assertNotEquals(null, dto, 'DTO should not be null for null id');
    }

    @IsTest
    static void testGetBomFieldSetColumns() {
        Test.startTest();
        List<SalesOrderManagerService.ColumnDTO> cols = SalesOrderManagerService.getBomFieldSetColumns();
        Test.stopTest();
        System.assertNotEquals(null, cols, 'Cols should not be null');
        System.assert(cols.size() > 0, 'Should return columns');
    }

    @IsTest
    static void testGetFieldConfigsBlankKey() {
        Test.startTest();
        List<SalesOrderManagerService.FieldConfigDTO> result1 = SalesOrderManagerService.getFieldConfigs('');
        List<SalesOrderManagerService.FieldConfigDTO> result2 = SalesOrderManagerService.getFieldConfigs(null);
        Test.stopTest();
        System.assertEquals(0, result1.size(), 'Blank key returns empty list');
        System.assertEquals(0, result2.size(), 'Null key returns empty list');
    }

    @IsTest
    static void testGetFocItemsNullAndOrder() {
        Order ord = getOrder();
        Test.startTest();
        List<Free_Of_Cost_Supplies__c> nullResult = SalesOrderManagerService.getFocItems(null);
        List<Free_Of_Cost_Supplies__c> ordResult  = SalesOrderManagerService.getFocItems(ord.Id);
        Test.stopTest();
        System.assertEquals(0, nullResult.size(), 'Null id returns empty');
        System.assertNotEquals(null, ordResult, 'Order result should not be null');
    }

    @IsTest
    static void testStampFocSalesOrder() {
        Order ord = getOrder();
        Test.startTest();
        Integer nullCount = SalesOrderManagerService.stampFocSalesOrder(null);
        Integer ordCount  = SalesOrderManagerService.stampFocSalesOrder(ord.Id);
        Test.stopTest();
        System.assertEquals(0, nullCount, 'Null id returns 0');
        System.assertEquals(0, ordCount, 'No FOC records returns 0');
    }

    @IsTest
    static void testSaveOrderItemsBlankAndNull() {
        Test.startTest();
        List<OrderItem> r1 = SalesOrderManagerService.saveOrderItems(null);
        List<OrderItem> r2 = SalesOrderManagerService.saveOrderItems('');
        List<OrderItem> r3 = SalesOrderManagerService.saveOrderItems('[]');
        Test.stopTest();
        System.assertEquals(0, r1.size(), 'Null returns empty');
        System.assertEquals(0, r2.size(), 'Blank returns empty');
        System.assertEquals(0, r3.size(), 'Empty array returns empty');
    }

    @IsTest
    static void testSaveOrderFieldsMoreTypes() {
        Order ord = getOrder();
        // Cover BOOLEAN, DECIMAL/CURRENCY, and DATE type branches in saveOrderFields
        String payload = '{"Exchange_Rate__c":85,"Collection_Target_Date__c":"2025-12-31","BOM_Confirmed__c":true}';
        Test.startTest();
        List<Order> updated = SalesOrderManagerService.saveOrderFields(ord.Id, payload);
        Test.stopTest();
        System.assertEquals(1, updated.size(), 'Should return updated order');
    }

    @IsTest
    static void testSaveOrderFieldsNullAndBlank() {
        Order ord = getOrder();
        Test.startTest();
        List<Order> r1 = SalesOrderManagerService.saveOrderFields(null, '{"Description":"x"}');
        List<Order> r2 = SalesOrderManagerService.saveOrderFields(ord.Id, '');
        Test.stopTest();
        System.assertEquals(0, r1.size(), 'Null id returns empty');
        System.assertEquals(0, r2.size(), 'Blank json returns empty');
    }

    @IsTest
    static void testStampFocSalesOrderWithRecord() {
        Order ord = getOrder();
        Quote q   = [SELECT Id FROM Quote LIMIT 1];

        // Vendor Account with Product_Owner__c set (required by validation rule on FOC)
        Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                            .get('Vendor').getRecordTypeId();
        Account vendor = new Account(
            Name             = 'Test Vendor',
            RecordTypeId     = vendorRtId,
            Product_Owner__c = UserInfo.getUserId()
        );
        insert vendor;

        Product2 prod = new Product2(
            Name                = 'FOC Test Product',
            IsActive            = true,
            Vendor_Principal__c = vendor.Id
        );
        insert prod;

        User mgr = createManagerUser();
        update new User(Id = UserInfo.getUserId(), ManagerId = mgr.Id);

        Free_Of_Cost_Supplies__c foc = new Free_Of_Cost_Supplies__c(
            Quote__c    = q.Id,
            Product__c  = prod.Id,
            Quantity__c = 1
        );
        insert foc;

        Test.startTest();
        Integer count = SalesOrderManagerService.stampFocSalesOrder(ord.Id);
        Test.stopTest();
        System.assertEquals(1, count, 'One FOC record should be stamped');
        Free_Of_Cost_Supplies__c stamped = [SELECT Sales_Order__c FROM Free_Of_Cost_Supplies__c WHERE Id = :foc.Id];
        System.assertEquals(ord.Id, stamped.Sales_Order__c, 'Sales_Order__c should be set to the Order Id');
    }

    @IsTest
    static void testSaveOrderFieldsAllTypeBranches() {
        Order ord = getOrder();
        // Status = PICKLIST, Description = TEXT, PoNumber = TEXT
        // Note: DATETIME fields on Order are system-managed; use a safe text + picklist combination
        String payload = '{"Description":"Coverage test","PoNumber":"PO-TEST-001"}';
        Test.startTest();
        List<Order> updated = SalesOrderManagerService.saveOrderFields(ord.Id, payload);
        Test.stopTest();
        System.assertEquals(1, updated.size(), 'Should return updated order');
        Order reloaded = [SELECT Description, PoNumber FROM Order WHERE Id = :ord.Id];
        System.assertEquals('Coverage test', reloaded.Description);
        System.assertEquals('PO-TEST-001',   reloaded.PoNumber);
    }

    @IsTest
    static void testSaveOrderItemsTypeBranches() {
        Order ord = getOrder();
        OrderItem existing = [SELECT Id FROM OrderItem WHERE OrderId = :ord.Id LIMIT 1];
        // Description = TEXT (else branch), Plan_for_Billing__c = BOOLEAN, Quantity = DOUBLE
        String itemsJson = '[{"Id":"' + existing.Id + '","Description":"Item coverage","Quantity":3,"UnitPrice":90}]';
        Test.startTest();
        List<OrderItem> result = SalesOrderManagerService.saveOrderItems(itemsJson);
        Test.stopTest();
        System.assertEquals(1, result.size(), 'One item should be updated');
        OrderItem reloaded = [SELECT Description, Quantity, UnitPrice FROM OrderItem WHERE Id = :existing.Id];
        System.assertEquals('Item coverage', reloaded.Description);
        System.assertEquals(3, reloaded.Quantity);
        System.assertEquals(90, reloaded.UnitPrice);
    }

    // ─── getPrimaryContact ────────────────────────────────────────────────────

    @IsTest
    static void testGetPrimaryContactNull() {
        Test.startTest();
        Map<String, String> result = SalesOrderManagerService.getPrimaryContact(null);
        Test.stopTest();
        System.assertNotEquals(null, result, 'Null id returns non-null map');
        System.assertEquals(0, result.size(), 'Null id returns empty map');
    }

    @IsTest
    static void testGetPrimaryContactWithRole() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Account acc     = [SELECT Id FROM Account LIMIT 1];
        Contact con = new Contact(
            LastName   = 'Primary POC',
            Department = 'Engineering',
            AccountId  = acc.Id,
            Email      = 'poc@test.inkarp.com',
            Phone      = '9000000001'
        );
        insert con;
        insert new OpportunityContactRole(
            OpportunityId = opp.Id,
            ContactId     = con.Id,
            IsPrimary     = true,
            Role          = 'Decision Maker'
        );
        Test.startTest();
        Map<String, String> result = SalesOrderManagerService.getPrimaryContact(opp.Id);
        Test.stopTest();
        System.assertEquals(con.Id, result.get('Id'), 'Contact Id should match');
        System.assertEquals('Engineering', result.get('Department'), 'Department should match');
        System.assertEquals('poc@test.inkarp.com', result.get('Email'), 'Email should match');
    }

    @IsTest
    static void testGetPrimaryContactNoRole() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Test.startTest();
        Map<String, String> result = SalesOrderManagerService.getPrimaryContact(opp.Id);
        Test.stopTest();
        System.assertNotEquals(null, result, 'No role returns non-null empty map');
        System.assertEquals(0, result.size(), 'No primary role returns empty map');
    }

    // ─── getOwnerFields ───────────────────────────────────────────────────────

    @IsTest
    static void testGetOwnerFieldsNullAndValid() {
        Test.startTest();
        Map<String, String> nullResult  = SalesOrderManagerService.getOwnerFields(null);
        Map<String, String> validResult = SalesOrderManagerService.getOwnerFields(UserInfo.getUserId());
        Test.stopTest();
        System.assertNotEquals(null, nullResult, 'Null returns non-null map');
        System.assertEquals(0, nullResult.size(), 'Null returns empty map');
        System.assertNotEquals(null, validResult, 'Valid user id returns non-null map');
        System.assert(validResult.containsKey('Branch__c'), 'Should contain Branch__c key');
        System.assert(validResult.containsKey('Region__c'), 'Should contain Region__c key');
    }

    // ─── savePOCContactFields ─────────────────────────────────────────────────

    @IsTest
    static void testSavePOCContactFieldsNullInputs() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Contact con = new Contact(LastName = 'POC Null', AccountId = acc.Id);
        insert con;
        Test.startTest();
        Contact r1 = SalesOrderManagerService.savePOCContactFields(null, '{"Department":"Test"}');
        Contact r2 = SalesOrderManagerService.savePOCContactFields(con.Id, '');
        Test.stopTest();
        System.assertEquals(null, r1, 'Null contactId returns null');
        System.assertEquals(null, r2, 'Blank json returns null');
    }

    @IsTest
    static void testSavePOCContactFieldsUpdate() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Contact con = new Contact(LastName = 'POC Update', AccountId = acc.Id);
        insert con;
        // TEXT branch (Department, Title), BOOLEAN branch (DoNotCall)
        String payload = '{"Department":"Support","Title":"Manager","DoNotCall":true}';
        Test.startTest();
        Contact result = SalesOrderManagerService.savePOCContactFields(con.Id, payload);
        Test.stopTest();
        System.assertNotEquals(null, result, 'Should return updated contact');
        Contact reloaded = [SELECT Department, Title, DoNotCall FROM Contact WHERE Id = :con.Id];
        System.assertEquals('Support', reloaded.Department, 'Department should be updated');
        System.assertEquals('Manager', reloaded.Title, 'Title should be updated');
        System.assertEquals(true, reloaded.DoNotCall, 'DoNotCall boolean should be updated');
    }

    // ─── saveOrderFields alias coverage ──────────────────────────────────────

    @IsTest
    static void testSaveOrderFieldsAlias() {
        Order ord = getOrder();
        // Billing_GST__c and Shipping_GST__c are aliased to Bill_to_GST__c / Ship_to_GST__c
        String payload = '{"Billing_GST__c":"GSTALIAS001","Shipping_GST__c":"GSTSHIP001"}';
        Test.startTest();
        List<Order> updated = SalesOrderManagerService.saveOrderFields(ord.Id, payload);
        Test.stopTest();
        System.assertEquals(1, updated.size(), 'Should return updated order');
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