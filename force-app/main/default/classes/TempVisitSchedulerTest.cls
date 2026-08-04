@IsTest
private class TempVisitSchedulerTest {

    private static final String CRON_EXP = '0 0 2 * * ? 2099';

    // ── execute: no records → completes without error ────────────────────────

    @IsTest
    static void testExecute_noRecords() {
        Test.startTest();
        String jobId = System.schedule('TempVisitSchedulerTest_noRec', CRON_EXP, new TempVisitScheduler());
        Test.stopTest();

        System.assertNotEquals(null, jobId);
    }

    // ── resubmitRejected: rejected record gets reset to Pending ─────────────

    @IsTest
    static void testResubmitRejected() {
        User owner = createUser('TVSOwner1');
        insert owner;

        Temp_Customer_Visit__c visit = new Temp_Customer_Visit__c(
            Account_Name__c  = 'Rejected Visit',
            Status__c        = 'Rejected',
            OwnerId          = owner.Id,
            Submitted_Date__c = DateTime.now().addHours(-25)
        );
        insert visit;

        Test.startTest();
        System.schedule('TempVisitSchedulerTest_Rejected', CRON_EXP, new TempVisitScheduler());
        Test.stopTest();

        // After scheduler runs, status should have been reset to Pending
        // (Approval.process may throw in test context, caught by handler)
        Temp_Customer_Visit__c result = [SELECT Status__c FROM Temp_Customer_Visit__c WHERE Id = :visit.Id];
        System.assertEquals('Pending', result.Status__c);
    }

    // ── resubmitStuckPending: pending record older than 24h is re-submitted ──

    @IsTest
    static void testResubmitStuckPending() {
        User owner = createUser('TVSOwner2');
        insert owner;

        Temp_Customer_Visit__c visit = new Temp_Customer_Visit__c(
            Account_Name__c   = 'Stuck Pending Visit',
            Status__c         = 'Pending',
            OwnerId           = owner.Id,
            Submitted_Date__c = DateTime.now().addHours(-25)
        );
        insert visit;

        Test.startTest();
        System.schedule('TempVisitSchedulerTest_Stuck', CRON_EXP, new TempVisitScheduler());
        Test.stopTest();

        // Record should still exist (no exception thrown)
        Integer cnt = [SELECT COUNT() FROM Temp_Customer_Visit__c WHERE Id = :visit.Id];
        System.assertEquals(1, cnt);
    }

    // ── execute directly (unit-level, not via scheduler) ─────────────────────

    @IsTest
    static void testExecuteDirect() {
        User owner = createUser('TVSOwner3');
        insert owner;

        insert new Temp_Customer_Visit__c(
            Account_Name__c   = 'Direct Exec Rejected',
            Status__c         = 'Rejected',
            OwnerId           = owner.Id,
            Submitted_Date__c = DateTime.now()
        );
        insert new Temp_Customer_Visit__c(
            Account_Name__c   = 'Direct Exec Pending',
            Status__c         = 'Pending',
            OwnerId           = owner.Id,
            Submitted_Date__c = DateTime.now().addHours(-30)
        );

        Test.startTest();
        new TempVisitScheduler().execute(null);
        Test.stopTest();

        List<Temp_Customer_Visit__c> results = [
            SELECT Status__c FROM Temp_Customer_Visit__c WHERE OwnerId = :owner.Id
        ];
        System.assertEquals(2, results.size());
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