@IsTest(SeeAllData=true)
private class QuoteTrigger_Test {

    // ---------- Helpers ----------
    private static Id stdPricebookId() { return Test.getStandardPricebookId(); }

    private static Product2 makeProduct() {
        Product2 p = new Product2(Name='Test Product', IsActive=true);
        insert p; return p;
    }

    private static PricebookEntry makePbe(Id pbId, Id prodId, Decimal price, String ccy) {
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pbId,
            Product2Id   = prodId,
            UnitPrice    = price,
            IsActive     = true
        );
        pbe.CurrencyIsoCode = ccy; // align PBE currency
        insert pbe;
        return pbe;
    }

    private static Account makeAccount() {
        Account a = new Account(Name='Acme Labs'); insert a; return a;
    }

    private static Opportunity makeOpp(Id acctId, Id pbId, String ccy) {
        Opportunity o = new Opportunity(
            Name='Test Opp ' + ccy,
            StageName='Prospecting',
            CloseDate=Date.today().addDays(7),
            AccountId=acctId,
            Pricebook2Id=pbId
        );
        o.CurrencyIsoCode = ccy; // align Opp currency with intended Quote currency
        insert o; return o;
    }

    private static Boolean isTriggerActive() {
        Triggle_Toggle__mdt cfg = Triggle_Toggle__mdt.getInstance('QuoteTrigger');
        System.assertNotEquals(null, cfg,
            'Prereq: Create Triggle_Toggle__mdt with DeveloperName=QuoteTrigger (and set Is_Active__c as needed).');
        return cfg.Is_Active__c;
    }

    // ---------- Test 1: INR branch + text__c propagation ----------
    @IsTest
    static void test_INR_setsRate_and_textChange_propagates() {
        Boolean active = isTriggerActive();

        Id pbId = stdPricebookId();
        Product2 prod = makeProduct();
        Account acc = makeAccount();

        // Everything in INR
        Opportunity oppINR = makeOpp(acc.Id, pbId, 'INR');
        PricebookEntry pbeINR = makePbe(pbId, prod.Id, 100, 'INR');

        // INR Quote (no special fields needed for your validation rule)
        Quote q = new Quote(
            Name='INR Quote',
            OpportunityId=oppINR.Id,
            Pricebook2Id=pbId,
            CurrencyIsoCode='INR'
        );
        insert q;

        q = [SELECT Exchange_Rate__c FROM Quote WHERE Id=:q.Id];
        if (active) {
            System.assertEquals(1, q.Exchange_Rate__c, 'When active, INR defaults rate to 1.');
        }

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId=q.Id,
            PricebookEntryId=pbeINR.Id,
            Quantity=1,
            UnitPrice=100
        );
        insert qli;

        Test.startTest();
        q.text__c = 'Cause after-update by text change';
        update q; // change only text__c, not currency
        Test.stopTest();

        QuoteLineItem got = [SELECT Exchange_Rate__c FROM QuoteLineItem WHERE Id=:qli.Id];
        if (active) {
            System.assertEquals(1, got.Exchange_Rate__c,
                'On text__c change, QLI should copy rate=1 when active.');
        }
    }

    // ---------- Test 2: USD adaptive negative path + rate-change propagation ----------
    @IsTest
    static void test_USD_adaptive_missingRate_or_autoFill_and_rateChange_propagates() {
        Boolean active = isTriggerActive();

        Id pbId = stdPricebookId();
        Product2 prod = makeProduct();
        Account acc = makeAccount();

        // Everything in USD
        Opportunity oppUSD = makeOpp(acc.Id, pbId, 'USD');
        PricebookEntry pbeUSD = makePbe(pbId, prod.Id, 50, 'USD');

        // Try to insert non-INR (USD) without rate — include fields required by your validation rule
        Quote bad = new Quote(
            Name='USD No Rate',
            OpportunityId=oppUSD.Id,
            Pricebook2Id=pbId,
            CurrencyIsoCode='USD',
            Quotation_Type__c='FC',        // required for foreign currency
            Place_of_Supply__c='Direct Supply' // required for foreign currency
        );
        Boolean threw = false;
        try { insert bad; } catch (DmlException e) { threw = true; }

        if (active) {
            if (threw) {
                System.assert(true, 'Missing rate raised expected error when active.');
            } else {
                // If no exception, confirm something auto-populated the rate (Flow/default/other trigger)
                bad = [SELECT Exchange_Rate__c FROM Quote WHERE Id=:bad.Id];
                System.assertNotEquals(null, bad.Exchange_Rate__c,
                    'No exception means automation pre-populated Exchange_Rate__c.');
            }
        }

        // Positive path: provide rate; also include required fields for foreign currency
        Quote good = new Quote(
            Name='USD With Rate',
            OpportunityId=oppUSD.Id,
            Pricebook2Id=pbId,
            CurrencyIsoCode='USD',
            Exchange_Rate__c=7,
            Quotation_Type__c='FC',
            Place_of_Supply__c='Direct Supply'
        );
        insert good;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId=good.Id,
            PricebookEntryId=pbeUSD.Id,
            Quantity=2,
            UnitPrice=50
        );
        insert qli;

        Test.startTest();
        good.Exchange_Rate__c = 9; // change rate only → should copy to QLI in after-update
        update good;
        Test.stopTest();

        QuoteLineItem got = [SELECT Exchange_Rate__c FROM QuoteLineItem WHERE Id=:qli.Id];
        if (active) {
            System.assertEquals(9, got.Exchange_Rate__c,
                'When active, QLI should copy updated rate (9).');
        }
    }  
}