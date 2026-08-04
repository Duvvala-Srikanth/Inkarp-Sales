@IsTest
private class OrderDateReminderSchedulerTest {

    private static final String CRON_EXP = '0 0 7 * * ? 2099';

    // ── scheduleJob: registers job successfully ───────────────────────────────

    @IsTest
    static void testScheduleJob() {
        Test.startTest();
        OrderDateReminderScheduler.scheduleJob();
        Test.stopTest();

        List<CronTrigger> jobs = [
            SELECT Id, CronJobDetail.Name
            FROM CronTrigger
            WHERE CronJobDetail.Name = 'OrderDateReminderScheduler'
        ];
        System.assertEquals(1, jobs.size(), 'Exactly one job should be scheduled');
    }

    // ── scheduleJob: re-scheduling aborts existing job before creating new ────

    @IsTest
    static void testScheduleJob_replacesExisting() {
        Test.startTest();
        OrderDateReminderScheduler.scheduleJob();
        OrderDateReminderScheduler.scheduleJob(); // second call should replace
        Test.stopTest();

        List<CronTrigger> jobs = [
            SELECT Id FROM CronTrigger
            WHERE CronJobDetail.Name = 'OrderDateReminderScheduler'
        ];
        System.assertEquals(1, jobs.size(), 'Should only have one active job after re-scheduling');
    }

    // ── execute: fires batch without error ───────────────────────────────────

    @IsTest
    static void testExecute() {
        Test.startTest();
        String jobId = System.schedule('OdrSchedTest', CRON_EXP, new OrderDateReminderScheduler());
        Test.stopTest();

        System.assertNotEquals(null, jobId);
    }
}