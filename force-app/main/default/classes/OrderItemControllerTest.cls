@isTest
private class OrderItemControllerTest {

    @isTest static void testGetAndUpdateOrderItems_andPicklists_andCheckAccess() {

        // Disable OrderItem trigger to prevent 'RTF SO Margin Approval Request'
        // Flow from auto-submitting Order for approval mid-trigger (unrelated to this test)
        TriggerSettings__c settings = TriggerSettings__c.getInstance();
        if (settings == null) {
            settings = new TriggerSettings__c();
        }
        settings.Disable_OrderItem_Trigger__c = true;
        upsert settings;

        // Create Account
        Account acc = new Account(Name = 'TDF Acc ' + Datetime.now().getTime());
        insert acc;

        // Create Product and both standard + custom pricebook entries.
        // Standard PBE is required before creating any custom PBE for a product.
        Pricebook2 pb = new Pricebook2(Name = 'OIC PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;
        Product2 p = new Product2(Name = 'OIC Product ' + Datetime.now().getTime(), IsActive = true);
        insert p;

        Id standardPbId = Test.getStandardPricebookId();
        insert new PricebookEntry(
            Pricebook2Id    = standardPbId,
            Product2Id      = p.Id,
            UnitPrice       = 10,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id    = pb.Id,
            Product2Id      = p.Id,
            UnitPrice       = 10,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );
        insert pbe;

        // Block_Closed_Won_if_PO_incomplete VR requires PO fields when StageName = 'Closed Won'
        // Required_Fields_For_Closed_Won_Stage VR requires Won_Against_Competitors__c
        Opportunity opp = new Opportunity(
            Name                       = 'OIC Opp',
            AccountId                  = acc.Id,
            CloseDate                  = Date.today(),
            StageName                  = 'Closed Won',
            Pricebook2Id               = pb.Id,
            PO_Received__c             = true,
            PO_Number__c               = 'TEST-PO-001',
            PO_Value__c                = 1000,
            PO_Date__c                 = Date.today(),
            Won_Against_Competitors__c = 'Test Competitor'
        );
        insert opp;

        // Insert Quote as Draft first, then transition to Accepted
        // (VR blocks direct insert as Accepted, and lookup filter on Order.QuoteId requires Accepted)
        Quote q = new Quote(
            Name          = 'OIC Quote',
            OpportunityId = opp.Id,
            Pricebook2Id  = pb.Id,
            Status        = 'Draft'
        );
        insert q;
        q.Status = 'Accepted';
        update q;

        // Create Order
        Order ord = new Order(
            AccountId                 = acc.Id,
            QuoteId                   = q.Id,
            EffectiveDate             = Date.today(),
            Status                    = 'Sales Order Setup',
            OwnerId                   = UserInfo.getUserId(),
            Pricebook2Id              = pb.Id,
            CurrencyIsoCode           = 'INR',
            Exchange_Rate__c          = 1,
            ShippingStreet            = '123 Test St',
            ShippingCity              = 'Rajasthan',
            ShippingState             = 'Rajasthan',
            ShippingPostalCode        = '400001',
            Collection_Target_Date__c = Date.valueOf('2025-03-31')
        );
        insert ord;

        // Create OrderItem
        OrderItem oi = new OrderItem(
            OrderId          = ord.Id,
            PricebookEntryId = pbe.Id,
            Quantity         = 2,
            UnitPrice        = 10
        );
        insert oi;

        // Test getOrderItems
        Test.startTest();
        List<OrderItem> items = OrderItemController.getOrderItems(ord.Id);

        System.assert(items != null && items.size() == 1, 'Should return the created order item');

        // Test updateStatuses: change Inventory_Status__c and Tentative_Shipment_Date__c
        OrderItem updateStub = new OrderItem(Id = oi.Id);
        updateStub.Inventory_Status__c        = 'Non-Stock';
        updateStub.Tentative_Shipment_Date__c = Date.today().addDays(5);

        OrderItemController.updateStatuses(new List<OrderItem>{ updateStub });
        Test.stopTest();

        OrderItem refreshed = [
            SELECT Id, Inventory_Status__c, Tentative_Shipment_Date__c
            FROM OrderItem
            WHERE Id = :oi.Id
        ];
        System.assertEquals('Non-Stock', refreshed.Inventory_Status__c, 'Inventory status should be updated');
        System.assertEquals(Date.today().addDays(5), refreshed.Tentative_Shipment_Date__c, 'Tentative shipment date should be updated');

        // Test checkEditAccess (likely false in test context)
        Boolean hasAccess = OrderItemController.checkEditAccess();
        System.assertEquals(false, hasAccess, 'By default test user should not have the permission set assignment');

        // Test getPicklistValues returns expected keys
        Map<String, List<String>> picklists = OrderItemController.getPicklistValues();
        System.assert(picklists.containsKey('Inventory_Status__c'), 'Picklists should contain Inventory_Status__c');
        System.assert(picklists.containsKey('Payment_Status__c'),   'Picklists should contain Payment_Status__c');
    }

    @isTest static void testUpdateAllOrderItemFields() {
        // Disable OrderItem trigger
        TriggerSettings__c settings = TriggerSettings__c.getInstance();
        if (settings == null) {
            settings = new TriggerSettings__c();
        }
        settings.Disable_OrderItem_Trigger__c = true;
        upsert settings;

        // Create Account
        Account acc = new Account(Name = 'Test Acc ' + Datetime.now().getTime());
        insert acc;

        // Create Vendor for testing Vendor__c field
        Account vendor = new Account(Name = 'Test Vendor ' + Datetime.now().getTime());
        insert vendor;

        // Create Product and pricebook entries
        Pricebook2 pb = new Pricebook2(Name = 'Test PB ' + Datetime.now().getTime(), IsActive = true);
        insert pb;
        Product2 p = new Product2(Name = 'Test Product ' + Datetime.now().getTime(), IsActive = true);
        insert p;

        Id standardPbId = Test.getStandardPricebookId();
        insert new PricebookEntry(
            Pricebook2Id    = standardPbId,
            Product2Id      = p.Id,
            UnitPrice       = 100,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id    = pb.Id,
            Product2Id      = p.Id,
            UnitPrice       = 100,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );
        insert pbe;

        // Create Opportunity
        Opportunity opp = new Opportunity(
            Name                       = 'Test Opp',
            AccountId                  = acc.Id,
            CloseDate                  = Date.today(),
            StageName                  = 'Closed Won',
            Pricebook2Id               = pb.Id,
            PO_Received__c             = true,
            PO_Number__c               = 'TEST-PO-002',
            PO_Value__c                = 2000,
            PO_Date__c                 = Date.today(),
            Won_Against_Competitors__c = 'Test Competitor'
        );
        insert opp;

        // Create Quote
        Quote q = new Quote(
            Name          = 'Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id  = pb.Id,
            Status        = 'Draft'
        );
        insert q;
        q.Status = 'Accepted';
        update q;

        // Create Order
        Order ord = new Order(
            AccountId                 = acc.Id,
            QuoteId                   = q.Id,
            EffectiveDate             = Date.today(),
            Status                    = 'Sales Order Setup',
            OwnerId                   = UserInfo.getUserId(),
            Pricebook2Id              = pb.Id,
            CurrencyIsoCode           = 'INR',
            Exchange_Rate__c          = 1,
            ShippingStreet            = '456 Test St',
            ShippingCity              = 'Mumbai',
            ShippingState             = 'Maharashtra',
            ShippingPostalCode        = '400002',
            Collection_Target_Date__c = Date.today().addDays(30)
        );
        insert ord;

        // Create OrderItem
        OrderItem oi = new OrderItem(
            OrderId          = ord.Id,
            PricebookEntryId = pbe.Id,
            Quantity         = 5,
            UnitPrice        = 100
        );
        insert oi;

        Test.startTest();
        
        // Test updating all fields covered in lines 30-67
        OrderItem updateStub = new OrderItem(Id = oi.Id);
        updateStub.Payment_Status__c        = 'Received';
        updateStub.Material_Status__c       = 'Received in Stock';
        updateStub.Inventory_Status__c      = 'Stock';
        updateStub.Dispatch_Status__c       = 'Fully Dispatched';
        updateStub.Installation_Status__c   = 'Installed';
        updateStub.SO_Number__c             = 'SO-12345';
        updateStub.Invoice_Number__c        = 'INV-67890';
        updateStub.Invoice_Dates__c         = '2026-04-01';
        updateStub.Order_OC_Number__c       = 'OC-98765';
        updateStub.Tentative_Shipment_Date__c = Date.today().addDays(10);
        updateStub.Plan_for_Billing__c      = 'Full';
        updateStub.Pending_Quantity__c      = 2;
        updateStub.Vendor__c                = vendor.Id;
        updateStub.Pending_Reason__c        = 'Stock Not Available';
        updateStub.Pending_Amount__c        = 500;

        OrderItemController.updateStatuses(new List<OrderItem>{ updateStub });
        
        Test.stopTest();

        // Verify all fields were updated correctly
        OrderItem refreshed = [
            SELECT Id, Payment_Status__c, Material_Status__c, Dispatch_Status__c, 
                   Installation_Status__c, SO_Number__c, Invoice_Number__c, Invoice_Dates__c,
                   Order_OC_Number__c, Plan_for_Billing__c, Pending_Quantity__c, Vendor__c,
                   Pending_Reason__c, Pending_Amount__c
            FROM OrderItem
            WHERE Id = :oi.Id
        ];

        System.assertEquals('Received', refreshed.Payment_Status__c, 'Payment_Status__c should be updated');
        System.assertEquals('Received in Stock', refreshed.Material_Status__c, 'Material_Status__c should be updated');
        System.assertEquals('Fully Dispatched', refreshed.Dispatch_Status__c, 'Dispatch_Status__c should be updated');
        System.assertEquals('Installed', refreshed.Installation_Status__c, 'Installation_Status__c should be updated');
        System.assertEquals('SO-12345', refreshed.SO_Number__c, 'SO_Number__c should be updated');
        System.assertEquals('INV-67890', refreshed.Invoice_Number__c, 'Invoice_Number__c should be updated');
        System.assertEquals('2026-04-01', refreshed.Invoice_Dates__c, 'Invoice_Dates__c should be updated');
        System.assertEquals('OC-98765', refreshed.Order_OC_Number__c, 'Order_OC_Number__c should be updated');
        System.assertEquals('Full', refreshed.Plan_for_Billing__c, 'Plan_for_Billing__c should be updated');
        System.assertEquals(2, refreshed.Pending_Quantity__c, 'Pending_Quantity__c should be updated');
        System.assertEquals(vendor.Id, refreshed.Vendor__c, 'Vendor__c should be updated');
        System.assertEquals('Stock Not Available', refreshed.Pending_Reason__c, 'Pending_Reason__c should be updated');
        System.assertEquals(500, refreshed.Pending_Amount__c, 'Pending_Amount__c should be updated');
    }
}