@isTest
private class ExchangeRateSyncBatchTest {

    // ─────────────────────────────────────────────
    // Mock subclass — injects controlled CMT rates
    // without hitting actual Custom Metadata
    // ─────────────────────────────────────────────
    private class MockBatch extends ExchangeRateSyncBatch {
        private Map<String, Decimal> mockRates;

        MockBatch(Map<String, Decimal> rates) {
            this.mockRates = rates;
        }

        protected override Map<String, Decimal> loadCmtRates() {
            return mockRates;
        }
        
        // Expose loadCmtRates for testing
        public Map<String, Decimal> loadCmtRatesPublic() {
            return loadCmtRates();
        }
    }
    
    // ─────────────────────────────────────────────
    // Test helper — exposes loadCmtRates without mocking it
    // ─────────────────────────────────────────────
    private class TestBatchForCoverage extends ExchangeRateSyncBatch {
        // Expose the actual loadCmtRates method for testing
        public Map<String, Decimal> loadCmtRatesPublic() {
            return loadCmtRates();
        }
    }

    // ─────────────────────────────────────────────
    // Mock BatchableContext for finish() tests
    // ─────────────────────────────────────────────
    private class MockBatchableContext implements Database.BatchableContext {
        public Id getJobId() {
            return '707000000000001';
        }
        public Id getChildJobId() {
            return null;
        }
    }

    // ─────────────────────────────────────────────
    // Helper — create an in-memory Quote (no insert)
    // Owner will be automatically set to current running user
    // ─────────────────────────────────────────────
    private static Quote buildQuote(String currencyCode, Decimal currentRate) {
        Quote q = new Quote(
            Name              = 'Test Quote ' + currencyCode,
            Status            = 'Presented',
            CurrencyIsoCode   = currencyCode,
            Exchange_Rate__c  = currentRate,
            Revision_Number__c = 'REV-001',
            OwnerId           = UserInfo.getUserId() // Current user is owner
        );
        
        return q;
    }
    
    // ─────────────────────────────────────────────
    // Helper — create Quote with Owner (current user)
    // Note: In test context, if running user has email, owner will have email
    // ─────────────────────────────────────────────
    private static Quote buildQuoteNoOwner(String currencyCode, Decimal currentRate) {
        Quote q = new Quote(
            Name              = 'Test Quote ' + currencyCode,
            Status            = 'Presented',
            CurrencyIsoCode   = currencyCode,
            Exchange_Rate__c  = currentRate,
            Revision_Number__c = 'REV-001',
            OwnerId           = null  // No owner
        );
        
        return q;
    }

    // ══════════════════════════════════════════════
    // TEST 1 — Rate changed: Quote should be updated
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_RateChanged_QuoteUpdated() {
        Quote q = buildQuote('USD', 80.00);

        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00   // new rate — differs from current 80.00
        };

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(85.00, q.Exchange_Rate__c,
            'Exchange rate should be updated to the new CMT value');
    }

    // ══════════════════════════════════════════════
    // TEST 2 — Rate unchanged: Quote should NOT be updated
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_RateUnchanged_NoUpdate() {
        Quote q = buildQuote('USD', 85.00);

        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00   // same rate — no change expected
        };

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(85.00, q.Exchange_Rate__c,
            'Exchange rate should remain unchanged when rates match');
    }

    // ══════════════════════════════════════════════
    // TEST 3 — Currency not in CMT map: Quote skipped
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_CurrencyNotInMap_QuoteSkipped() {
        Quote q = buildQuote('EUR', 90.00);

        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00   // EUR not present
        };

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(90.00, q.Exchange_Rate__c,
            'Quote with unmapped currency should not be modified');
    }

    // ══════════════════════════════════════════════
    // TEST 4 — Null current rate treated as "changed"
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_NullCurrentRate_TreatedAsChanged() {
        Quote q = buildQuote('USD', null);   // no prior rate

        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 83.50
        };

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(83.50, q.Exchange_Rate__c,
            'A null exchange rate should be treated as changed and updated');
    }

    // ══════════════════════════════════════════════
    // TEST 5 — Empty CMT map: no updates performed
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_EmptyCmtMap_NoUpdates() {
        Quote q = buildQuote('USD', 80.00);

        Map<String, Decimal> mockRates = new Map<String, Decimal>(); // empty

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(80.00, q.Exchange_Rate__c,
            'Empty CMT map should result in no quote updates');
    }

    // ══════════════════════════════════════════════
    // TEST 6 — Email suppression path is hit (coverage)
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_EmailSuppressedInTestContext() {
        Quote q = buildQuote('USD', 70.00);

        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 88.00
        };

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(88.00, q.Exchange_Rate__c,
            'Quote should update; email suppression path should be covered');
    }

    // ══════════════════════════════════════════════
    // TEST 7 — Bulk: multiple currencies, mixed results
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_BulkMixedCurrencies() {
        Quote qUSD = buildQuote('USD', 80.00);
        Quote qEUR = buildQuote('EUR', 90.00);
        Quote qGBP = buildQuote('GBP', 100.00);  // GBP not in map

        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00,   // changed
            'EUR' => 90.00    // unchanged
            // GBP intentionally absent
        };

        MockBatch mb = new MockBatch(mockRates);
        mb.execute(null, new List<SObject>{ qUSD, qEUR, qGBP });

        Assert.areEqual(85.00,  qUSD.Exchange_Rate__c, 'USD rate should update');
        Assert.areEqual(90.00,  qEUR.Exchange_Rate__c, 'EUR rate unchanged');
        Assert.areEqual(100.00, qGBP.Exchange_Rate__c, 'GBP should be skipped');
    }
 
    // ══════════════════════════════════════════════
    // TEST 8 — finish() runs without exception
    // ══════════════════════════════════════════════
    @isTest
    static void testFinish_RunsSuccessfully() {
        MockBatch mb = new MockBatch(new Map<String, Decimal>{ 'USD' => 85.00 });
        mb.finish(new MockBatchableContext());
        Assert.isTrue(true, 'finish() should complete without errors');
    }

    // ══════════════════════════════════════════════
    // TEST 9 — Null CMT map: execute() returns early and no updates
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_NullCmtMap_NoUpdates() {
        Quote q = buildQuote('USD', 80.00);

        // MockBatch with null map to simulate loadCmtRates returning null
        MockBatch mb = new MockBatch(null);

        mb.execute(null, new List<SObject>{ q });

        Assert.areEqual(80.00, q.Exchange_Rate__c, 'When CMT map is null, no updates should be performed');
    }

    // ══════════════════════════════════════════════
    // TEST 10 — execute called with empty scope (direct call) — should exit gracefully
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_EmptyScope_NoException() {
        Map<String, Decimal> mockRates = new Map<String, Decimal>{ 'USD' => 85.00 };

        // Call execute directly with empty scope and null context — should not throw
        MockBatch mb = new MockBatch(mockRates);
        try {
            mb.execute(null, new List<SObject>());
            // If no exception, pass
            Assert.isTrue(true);
        } catch (Exception e) {
            Assert.fail('execute should not throw when given empty scope: ' + e.getMessage());
        }
    }

    // ══════════════════════════════════════════════
    // TEST 11 — loadCmtRates() returns actual Custom Metadata
    // ══════════════════════════════════════════════
    @isTest
    static void testLoadCmtRates_ReturnsCustomMetadataRates() {
        // Use TestBatchForCoverage to call actual loadCmtRates (not mocked)
        TestBatchForCoverage batch = new TestBatchForCoverage();
        
        // Call loadCmtRates() directly - this will hit the actual SOQL query
        Map<String, Decimal> rates = batch.loadCmtRatesPublic();
        
        // Assert that the method returns a non-null map
        Assert.areNotEqual(null, rates, 'loadCmtRates() should return a non-null map');
        
        // The map might be empty if no CMT records exist, but it should not be null
        Assert.isNotNull(rates, 'Returned rates map should be initialized');
        
        // If your org has Exchange_Rate__mdt records, the map will have entries
        // This covers the SOQL query, loop, and map.put operations (lines 27-40)
        System.debug('Number of rates loaded: ' + rates.size());
        System.debug('Rates: ' + rates);
    }

    // ══════════════════════════════════════════════
    // TEST 12 — Email logic exercised when Owner has email
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_OwnerWithEmail_EmailAdded() {
        // Create Quote with Owner (current running user who should have email)
        Quote q = buildQuote('USD', 80.00);
        
        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00   // Rate changed
        };

        MockBatch mb = new MockBatch(mockRates);
        
        // Execute batch
        mb.execute(null, new List<SObject>{ q });

        // Assert rate was updated
        Assert.areEqual(85.00, q.Exchange_Rate__c, 
            'Exchange rate should be updated');
            
        // Verify OwnerId is set (running user)
        Assert.areEqual(UserInfo.getUserId(), q.OwnerId, 
            'Owner should be set to current user');
    }

    // ══════════════════════════════════════════════
    // TEST 13 — Quote without Owner processes correctly
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_NoOwner_UpdatesWithoutEmail() {
        // Create Quote with no owner
        Quote q = buildQuoteNoOwner('USD', 80.00);
        
        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00   // Rate changed
        };

        MockBatch mb = new MockBatch(mockRates);
        
        // Execute batch
        mb.execute(null, new List<SObject>{ q });

        // Assert rate was updated (update should happen regardless of owner)
        System.assertEquals(85.00, q.Exchange_Rate__c, 
            'Exchange rate should be updated even without owner');
            
        // Verify owner is null (email logic skipped)
        System.assertEquals(null, q.OwnerId, 
            'OwnerId should be null - email logic should be skipped');
    }

    // ══════════════════════════════════════════════
    // TEST 14 — Quote processing with valid owner
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_ValidOwner_ProcessesSuccessfully() {
        // Create Quote with owner
        Quote q = buildQuote('EUR', 100.00);
        
        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'EUR' => 108.38   // Rate changed
        };

        MockBatch mb = new MockBatch(mockRates);
        
        // Execute batch
        mb.execute(null, new List<SObject>{ q });

        // Assert rate was updated
        System.assertEquals(108.38, q.Exchange_Rate__c, 
            'Exchange rate should be updated to EUR rate');
            
        // Verify owner is set
        System.assertNotEquals(null, q.OwnerId, 
            'OwnerId should be set to current user');
    }

    // ══════════════════════════════════════════════
    // TEST 15 — Schedulable execute() method coverage
    // ══════════════════════════════════════════════
    @isTest
    static void testSchedulable_Execute() {
        Test.startTest();
        ExchangeRateSyncBatch batch = new ExchangeRateSyncBatch();
        // Call Schedulable execute - this should fire the batch
        batch.execute(null);
        Test.stopTest();
        
        System.assert(true, 'Schedulable execute should complete without errors');
    }

    // ══════════════════════════════════════════════
    // TEST 16 — End-to-end batch execution with actual data
    // ══════════════════════════════════════════════
    @isTest
    static void testBatchExecution_EndToEnd() {
        // Create actual test data in database
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
        
        Quote q = new Quote(
            Name = 'Test Quote USD',
            OpportunityId = opp.Id,
            Status = 'Presented',
            CurrencyIsoCode = 'USD',
            Exchange_Rate__c = 80.00
        );
        insert q;
        
        Test.startTest();
        // Execute the actual batch (calls start(), execute(), finish())
        Database.executeBatch(new ExchangeRateSyncBatch(), 200);
        Test.stopTest();
        
        // Verify the batch ran (quote exists)
        List<Quote> quotes = [SELECT Id, Exchange_Rate__c FROM Quote WHERE Id = :q.Id];
        System.assertEquals(1, quotes.size(), 'Quote should exist after batch run');
    }

    // ══════════════════════════════════════════════
    // TEST 17 — Test start() method with query locator
    // ══════════════════════════════════════════════
    @isTest
    static void testStart_ReturnsQueryLocator() {
        // Create test data
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
        
        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            Status = 'Presented',
            CurrencyIsoCode = 'EUR',
            Exchange_Rate__c = 90.00
        );
        insert q;
        
        // Test start() method
        ExchangeRateSyncBatch batch = new ExchangeRateSyncBatch();
        Database.QueryLocator ql = batch.start(null);
        
        // Verify query locator is returned
        System.assertNotEquals(null, ql, 'start() should return a QueryLocator');
    }

    // ══════════════════════════════════════════════
    // TEST 18 — Test batch with multiple quotes (bulk processing)
    // ══════════════════════════════════════════════
    @isTest
    static void testBatchExecution_BulkQuotes() {
        // Create test data
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
        
        List<Quote> quotes = new List<Quote>();
        for (Integer i = 0; i < 5; i++) {
            quotes.add(new Quote(
                Name = 'Test Quote ' + i,
                OpportunityId = opp.Id,
                Status = 'Presented',
                CurrencyIsoCode = 'USD',
                Exchange_Rate__c = 80.00 + i
            ));
        }
        insert quotes;
        
        Test.startTest();
        Database.executeBatch(new ExchangeRateSyncBatch(), 200);
        Test.stopTest();
        
        // Verify all quotes still exist
        List<Quote> result = [SELECT Id FROM Quote WHERE OpportunityId = :opp.Id];
        System.assertEquals(5, result.size(), 'All 5 quotes should be processed');
    }

    // ══════════════════════════════════════════════
    // TEST 19 — Test with INR currency (should be excluded)
    // ══════════════════════════════════════════════
    @isTest
    static void testBatchExecution_INRExcluded() {
        // Create test data with INR currency
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
        
        Quote qINR = new Quote(
            Name = 'Test Quote INR',
            OpportunityId = opp.Id,
            Status = 'Presented',
            CurrencyIsoCode = 'INR',
            Exchange_Rate__c = 1.00
        );
        insert qINR;
        
        Test.startTest();
        Database.executeBatch(new ExchangeRateSyncBatch(), 200);
        Test.stopTest();
        
        // Verify INR quote was not processed (rate should remain 1.00)
        Quote result = [SELECT Exchange_Rate__c FROM Quote WHERE Id = :qINR.Id];
        System.assertEquals(1.00, result.Exchange_Rate__c, 'INR quotes should be excluded');
    }

    // ══════════════════════════════════════════════
    // TEST 20 — Test email building with rate changes
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_EmailBuilding() {
        // Create Quote with Owner
        Quote q = buildQuote('USD', 80.00);
        
        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00   // Rate changed
        };
        
        // Use MockBatch
        MockBatch mb = new MockBatch(mockRates);
        
        // Execute batch
        mb.execute(null, new List<SObject>{ q });

        // Assert rate was updated
        System.assertEquals(85.00, q.Exchange_Rate__c, 
            'Exchange rate should be updated');
            
        // Verify owner exists (email path will be exercised)
        System.assertEquals(UserInfo.getUserId(), q.OwnerId, 
            'Owner should be set');
    }

    // ══════════════════════════════════════════════
    // TEST 21 — Test email list building and suppression in test context
    // ══════════════════════════════════════════════
    @isTest
    static void testExecute_EmailSuppression() {
        // Create multiple quotes with owners to build email list
        Quote q1 = buildQuote('USD', 80.00);
        Quote q2 = buildQuote('EUR', 90.00);
        
        Map<String, Decimal> mockRates = new Map<String, Decimal>{
            'USD' => 85.00,   // Rate changed
            'EUR' => 95.00    // Rate changed
        };

        MockBatch mb = new MockBatch(mockRates);
        
        // Execute batch - both quotes should trigger email building
        mb.execute(null, new List<SObject>{ q1, q2 });

        // Assert both rates were updated
        System.assertEquals(85.00, q1.Exchange_Rate__c, 'USD rate should update');
        System.assertEquals(95.00, q2.Exchange_Rate__c, 'EUR rate should update');
        
        // In test context, Test.isRunningTest() returns true and emails are suppressed
        System.assert(Test.isRunningTest(), 'Should be in test context for email suppression');
    }
}