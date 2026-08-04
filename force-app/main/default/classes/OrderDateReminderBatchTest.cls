@IsTest
private class OrderDateReminderBatchTest {

    @TestSetup
    static void setupData() {
        User mgr = createUser('OdrBatchMgr');
        insert mgr;

        User owner = createUser('OdrBatchOwner');
        owner.ManagerId = mgr.Id;
        insert owner;

        Account acc = new Account(Name = 'Order Reminder Test Acc');
        insert acc;

        Id pbId = Test.getStandardPricebookId();
        update new Pricebook2(Id = pbId, IsActive = true);

        Product2 prod = new Product2(Name = 'Reminder Test Product', IsActive = true);
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id    = pbId,
            Product2Id      = prod.Id,
            UnitPrice       = 100,
            IsActive        = true,
            CurrencyIsoCode = 'INR'
        );
        insert pbe;

        Opportunity opp = new Opportunity(
            Name                       = 'Reminder Test Opp',
            AccountId                  = acc.Id,
            CloseDate                  = Date.today(),
            StageName                  = 'Closed Won',
            Pricebook2Id               = pbId,
            CurrencyIsoCode            = 'INR',
            PO_Received__c             = true,
            PO_Number__c               = 'TEST-PO-001',
            PO_Value__c                = 1000,
            PO_Date__c                 = Date.today(),
            Won_Against_Competitors__c = 'Test Competitor'
        );
        insert opp;

        Quote q = new Quote(
            Name              = 'Reminder Test Quote',
            OpportunityId     = opp.Id,
            Pricebook2Id      = pbId,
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

        // Single Order with all four tracked date fields set to d1 / d7
        // so all batch code paths are exercised without needing multiple Orders.
        Date d1 = Date.today().addDays(1);
        Date d7 = Date.today().addDays(7);

        Order ord = new Order(
            AccountId                      = acc.Id,
            QuoteId                        = q.Id,
            OwnerId                        = owner.Id,
            Status                         = 'Sales Order Setup',
            EffectiveDate                  = Date.today(),
            Pricebook2Id                   = pbId,
            Checklist_Reference__c         = 'TEST-SO-001',
            CurrencyIsoCode                = 'INR',
            Exchange_Rate__c               = 1,
            BG_Collection_target_date__c   = d1,
            EMD_Collection_target_date__c  = d7,
            Collection_Target_Date__c      = d1,
            Payment_Followup_Date__c       = d7,
            ShippingStreet                 = '123 Test St',
            ShippingCity                   = 'Test City',
            ShippingState                  = 'Maharashtra',
            ShippingStateCode              = 'MH',
            ShippingCountry                = 'India',
            ShippingCountryCode            = 'IN',
            ShippingPostalCode             = '400001'
        );
        insert ord;
    }

    // ── Batch creates tasks and emails for matching date fields ──────────────

    @IsTest
    static void testBatch_createsTasks() {
        Test.startTest();
        Database.executeBatch(new OrderDateReminderBatch(), 200);
        Test.stopTest();

        List<Task> tasks = [SELECT Id, Subject, Priority, Status FROM Task WHERE Type = 'Reminder'];
        System.assert(tasks.size() > 0, 'Tasks should have been created for reminder orders');
        for (Task t : tasks) {
            System.assertEquals('High', t.Priority);
            System.assertEquals('Not Started', t.Status);
        }
    }

    // ── Batch produces no tasks when no date fields match ────────────────────

    @IsTest
    static void testBatch_noTasksForNonMatchingDates() {
        // Push all date fields out to 15 days so none match the 1-day/7-day windows
        Order ord = [SELECT Id FROM Order LIMIT 1];
        ord.BG_Collection_target_date__c  = Date.today().addDays(15);
        ord.EMD_Collection_target_date__c = Date.today().addDays(15);
        ord.Collection_Target_Date__c     = Date.today().addDays(15);
        ord.Payment_Followup_Date__c      = Date.today().addDays(15);
        update ord;

        Test.startTest();
        Database.executeBatch(new OrderDateReminderBatch(), 200);
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE Type = 'Reminder'];
        System.assertEquals(0, tasks.size(), 'No tasks should be created for non-matching dates');
    }

    // ── Batch with no orders at all ───────────────────────────────────────────

    @IsTest
    static void testBatch_noOrders() {
        delete [SELECT Id FROM Order];

        Test.startTest();
        Database.executeBatch(new OrderDateReminderBatch(), 200);
        Test.stopTest();

        List<Task> tasks = [SELECT Id FROM Task WHERE Type = 'Reminder'];
        System.assertEquals(0, tasks.size());
    }

    // ── Batch completes successfully ──────────────────────────────────────────

    @IsTest
    static void testBatch_finish() {
        Test.startTest();
        Id jobId = Database.executeBatch(new OrderDateReminderBatch(), 200);
        Test.stopTest();

        AsyncApexJob job = [SELECT Status FROM AsyncApexJob WHERE Id = :jobId];
        System.assertEquals('Completed', job.Status);
    }

    // ── Scheduler enqueues the batch ──────────────────────────────────────────

    @IsTest
    static void testSchedulerFiresBatch() {
        Test.startTest();
        OrderDateReminderScheduler.scheduleJob();
        Test.stopTest();

        List<CronTrigger> jobs = [
            SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = 'OrderDateReminderScheduler'
        ];
        System.assertEquals(1, jobs.size());
    }

    // ── Helper ────────────────────────────────────────────────────────────────

    private static User createUser(String alias) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        return new User(
            Alias            = alias.left(8),
            Email            = alias + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName         = alias,
            LanguageLocaleKey= 'en_US',
            LocaleSidKey     = 'en_US',
            ProfileId        = p.Id,
            TimeZoneSidKey   = 'America/Los_Angeles',
            UserName         = alias + '@example.testorg.com'
        );
    }
}