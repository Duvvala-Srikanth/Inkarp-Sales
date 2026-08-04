/**
 * Scheduler: runs OrderDateReminderBatch daily at 7:00 AM.
 *
 * To activate, run in Developer Console → Execute Anonymous:
 *   OrderDateReminderScheduler.scheduleJob();
 */
public class OrderDateReminderScheduler implements Schedulable {

    public static final String CRON_EXPRESSION = '0 0 7 * * ?'; // daily at 7 AM

    public static void scheduleJob() {
        for (CronTrigger ct : [
            SELECT Id FROM CronTrigger
            WHERE CronJobDetail.Name = 'OrderDateReminderScheduler'
        ]) {
            System.abortJob(ct.Id);
        }
        System.schedule('OrderDateReminderScheduler', CRON_EXPRESSION, new OrderDateReminderScheduler());
    }

    public void execute(SchedulableContext sc) {
        Database.executeBatch(new OrderDateReminderBatch(), 100);
    }
}