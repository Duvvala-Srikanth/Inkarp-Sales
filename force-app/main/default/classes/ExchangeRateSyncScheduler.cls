public class ExchangeRateSyncScheduler implements Schedulable {

    // Cron expression: runs daily at 1:00 AM
    public static final String CRON_EXPRESSION = '0 0 1 * * ?';

    /**
     * Schedule this job programmatically.
     * Call this from Developer Console → Execute Anonymous:
     *   ExchangeRateSyncScheduler.scheduleJob();
     */
    public static void scheduleJob() {
        // Abort any existing scheduled job with the same name to avoid duplicates
        for (CronTrigger ct : [
            SELECT Id FROM CronTrigger
            WHERE CronJobDetail.Name = 'ExchangeRateSyncScheduler'
        ]) {
            System.abortJob(ct.Id);
        }
        System.schedule('ExchangeRateSyncScheduler', CRON_EXPRESSION, new ExchangeRateSyncScheduler());
    }

    public void execute(SchedulableContext sc) {
        // ── Check if any Exchange_Rate__mdt record has EffectiveDate >= Today ──
        Date today = Date.today();
        List<Exchange_Rate__mdt> validRates = [
            SELECT Id, Currency_Code__c, Rate__c, Effective_Date__c
            FROM Exchange_Rate__mdt
            WHERE Effective_Date__c >= :today
        ];

        if (!validRates.isEmpty()) {
            // At least one rate record is effective today or in future — fire the batch
            Database.executeBatch(new ExchangeRateSyncBatch(), 200);
            System.debug('ExchangeRateSyncScheduler: Batch fired. Valid rate records found: ' + validRates.size());
        } else {
            System.debug('ExchangeRateSyncScheduler: No Exchange_Rate__mdt records with EffectiveDate >= today. Batch skipped.');
        }
    }
}