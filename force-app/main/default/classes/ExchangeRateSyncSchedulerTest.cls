@isTest
private class ExchangeRateSyncSchedulerTest {

    @isTest
    static void testScheduleJob_createsScheduledJob() {
        Test.startTest();
        ExchangeRateSyncScheduler.scheduleJob();
        Test.stopTest();

        // Verify the job was scheduled
        List<CronTrigger> scheduledJobs = [
            SELECT Id, CronJobDetail.Name, CronExpression, State
            FROM CronTrigger
            WHERE CronJobDetail.Name = 'ExchangeRateSyncScheduler'
        ];

        Assert.areEqual(1, scheduledJobs.size(), 'Expected exactly one scheduled job');
        Assert.areEqual('ExchangeRateSyncScheduler', scheduledJobs[0].CronJobDetail.Name,
            'Job name should match');
        Assert.areEqual(ExchangeRateSyncScheduler.CRON_EXPRESSION, scheduledJobs[0].CronExpression,
            'Cron expression should match');
    }

    @isTest
    static void testScheduleJob_abortsExistingJobBeforeScheduling() {
        // Schedule the job twice to test abort logic
        ExchangeRateSyncScheduler.scheduleJob();

        Test.startTest();
        ExchangeRateSyncScheduler.scheduleJob();
        Test.stopTest();

        // Should only have one active job (the second aborted the first)
        List<CronTrigger> scheduledJobs = [
            SELECT Id
            FROM CronTrigger
            WHERE CronJobDetail.Name = 'ExchangeRateSyncScheduler'
        ];

        Assert.areEqual(1, scheduledJobs.size(),
            'Should only have one scheduled job after aborting previous ones');
    }

    @isTest
    static void testExecute_schedulableContextRuns() {
        // Create schedulable instance
        ExchangeRateSyncScheduler scheduler = new ExchangeRateSyncScheduler();

        Test.startTest();
        // Execute the scheduled job
        // Note: Custom metadata (Exchange_Rate__mdt) cannot be inserted in tests,
        // so this test verifies the execute method runs without errors
        String jobId = System.schedule('Test_ExchangeRateSync', ExchangeRateSyncScheduler.CRON_EXPRESSION, scheduler);
        Test.stopTest();

        // Verify the job was scheduled successfully
        CronTrigger ct = [
            SELECT Id, CronJobDetail.Name, State
            FROM CronTrigger
            WHERE Id = :jobId
        ];

        Assert.isNotNull(ct, 'CronTrigger should exist');
        Assert.areEqual('Test_ExchangeRateSync', ct.CronJobDetail.Name, 'Job name should match');
    }

    @isTest
    static void testExecute_directCall_runsWithoutError() {
        // Direct invocation of execute method
        ExchangeRateSyncScheduler scheduler = new ExchangeRateSyncScheduler();

        Test.startTest();
        // Call execute directly with null context (allowed in tests)
        scheduler.execute(null);
        Test.stopTest();

        // No assertions needed - test passes if no exceptions are thrown
        // The execute method will query Exchange_Rate__mdt, which may return empty in test context
        Assert.isTrue(true, 'Execute method should complete without errors');
    }

    @isTest
    static void testCronExpression_isValid() {
        // Verify the cron expression format is valid
        String cronExpr = ExchangeRateSyncScheduler.CRON_EXPRESSION;

        Assert.isNotNull(cronExpr, 'Cron expression should not be null');
        Assert.areEqual('0 0 1 * * ?', cronExpr, 'Cron expression should be set to 1:00 AM daily');

        // Verify it can be used to schedule a job
        Test.startTest();
        String jobId = System.schedule('Test_CronValidation', cronExpr, new ExchangeRateSyncScheduler());
        Test.stopTest();

        Assert.isNotNull(jobId, 'Job should be scheduled successfully with the cron expression');
    }
}