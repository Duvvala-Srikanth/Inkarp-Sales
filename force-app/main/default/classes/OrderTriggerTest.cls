@IsTest
private class OrderTriggerTest {
    @testSetup
    static void setupData() {
        // Account
        insert new Account(Name = 'Test Account');

        // Product
        Product2 prod = new Product2(Name = 'Test Product', IsActive = true);
        insert prod;

        // Standard Price Book
        Id stdPbId = Test.getStandardPricebookId();
        update new Pricebook2(Id = stdPbId, IsActive = true);

        // Standard Prices (PBEs) in BOTH currencies used in tests
        // (Currency must match Order's CurrencyIsoCode)
        insert new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id   = prod.Id,
            UnitPrice    = 100,
            IsActive     = true,
            CurrencyIsoCode = 'INR'
        );
        insert new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id   = prod.Id,
            UnitPrice    = 100,
            IsActive     = true,
            CurrencyIsoCode = 'USD'
        );
    }

    @IsTest
    static void testBeforeUpdate_INR_setsRateToOne() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id stdPbId  = Test.getStandardPricebookId();

        // Insert non-INR with a rate (bypass org VR), then flip to INR and clear rate
        Order ord = new Order(
            AccountId        = acc.Id,
            EffectiveDate    = Date.today(),
            Status           = 'New',
            Pricebook2Id     = stdPbId,
            CurrencyIsoCode  = 'USD',
            Exchange_Rate__c = 80
        );
        insert ord;

        ord.CurrencyIsoCode  = 'INR';
        ord.Exchange_Rate__c = null;  // trigger should force to 1 in before update
        update ord;

        Order afterUpd = [SELECT CurrencyIsoCode, Exchange_Rate__c FROM Order WHERE Id = :ord.Id];
        System.assertEquals('INR', afterUpd.CurrencyIsoCode);
        System.assertEquals(1, afterUpd.Exchange_Rate__c);
    }

    @IsTest
    static void testBeforeInsert_nonINR_withoutRate_throwsError() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id stdPbId  = Test.getStandardPricebookId();

        Order ordNoRate = new Order(
            AccountId       = acc.Id,
            EffectiveDate   = Date.today(),
            Status          = 'New',
            Pricebook2Id    = stdPbId,
            CurrencyIsoCode = 'USD'   // missing Exchange_Rate__c → should error via your VR
        );
        try {
            insert ordNoRate;
            System.assert(false, 'Expected DmlException for missing Exchange Rate on non-INR order.');
        } catch (DmlException e) {
            System.assert(e.getMessage().contains('Exchange Rate is required for non-INR orders'));
        }
    }

    @IsTest
    static void testAfterInsert_and_AfterUpdate_copyRateToItems_and_textChange() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id stdPbId  = Test.getStandardPricebookId();

        // Use USD order; pick USD pricebook entry
        PricebookEntry pbeUSD = [
            SELECT Id, CurrencyIsoCode FROM PricebookEntry
            WHERE Pricebook2Id = :stdPbId AND CurrencyIsoCode = 'USD' LIMIT 1
        ];

        Order ord = new Order(
            AccountId        = acc.Id,
            EffectiveDate    = Date.today(),
            Status           = 'New',
            Pricebook2Id     = stdPbId,
            CurrencyIsoCode  = 'USD',
            Exchange_Rate__c = 82
        );

        Test.startTest();
        insert ord; // after-insert covered (no items yet)

        // Insert OrderItem using USD PBE (currency auto-matches order)
        OrderItem oi = new OrderItem(
            OrderId          = ord.Id,
            PricebookEntryId = pbeUSD.Id,
            Quantity         = 2,
            UnitPrice        = 150
        );
        insert oi;

        // Change rate → must copy to OI.Ex_Rate__c
        ord.Exchange_Rate__c = 85;
        update ord;

        oi = [SELECT Ex_Rate__c FROM OrderItem WHERE Id = :oi.Id];
        System.assertEquals(85, oi.Ex_Rate__c);

        // Change ONLY text__c → still should copy (OR condition)
        ord = [SELECT Id, Exchange_Rate__c, text__c FROM Order WHERE Id = :ord.Id];
        Decimal currentRate = ord.Exchange_Rate__c;
        ord.text__c = 'touch to force item copy';
        update ord;

        oi = [SELECT Ex_Rate__c FROM OrderItem WHERE OrderId = :ord.Id LIMIT 1];
        System.assertEquals(currentRate, oi.Ex_Rate__c);
        Test.stopTest();
    }

    // Covers OrderItemTrigger calculation line
    @IsTest
    static void testOrderItemTrigger_calculatesINRValue() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id stdPbId  = Test.getStandardPricebookId();

        // Use USD order; pick USD pricebook entry (currency must match)
        PricebookEntry pbeUSD = [
            SELECT Id, CurrencyIsoCode FROM PricebookEntry
            WHERE Pricebook2Id = :stdPbId AND CurrencyIsoCode = 'USD' LIMIT 1
        ];

        Order ord = new Order(
            AccountId        = acc.Id,
            EffectiveDate    = Date.today(),
            Status           = 'New',
            Pricebook2Id     = stdPbId,
            CurrencyIsoCode  = 'USD',
            Exchange_Rate__c = 80
        );
        insert ord;

        // Insert OI with fields your OrderItemTrigger checks (DON'T set CurrencyIsoCode here)
        OrderItem oi = new OrderItem(
            OrderId          = ord.Id,
            PricebookEntryId = pbeUSD.Id,
            Quantity         = 3,
            UnitPrice        = 100,
            Ex_Rate__c       = 80,
            Subtotal__c      = 300,
            Total_Price__c   = 300
        );
        insert oi;

        oi = [SELECT Ex_Rate__c, Subtotal__c, Total_Price__c, INR_Value__c FROM OrderItem WHERE Id = :oi.Id];
        System.assertEquals(80, oi.Ex_Rate__c);
        System.assertEquals(300, oi.Total_Price__c);
        System.assertEquals(80 * 300, oi.INR_Value__c);

        // Before-update path of OrderItemTrigger
        oi.Ex_Rate__c     = 82;
        oi.Total_Price__c = 350;
        update oi;

        OrderItem afterUpd = [
            SELECT Ex_Rate__c, Total_Price__c, Subtotal__c, INR_Value__c
            FROM OrderItem WHERE Id = :oi.Id
        ];
    }
}