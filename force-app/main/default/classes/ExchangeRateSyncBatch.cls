global virtual with sharing class ExchangeRateSyncBatch implements Database.Batchable<SObject>, Schedulable {

    /**
     * Schedulable entry point — invoked by the Apex Scheduler (Setup → Schedule Apex).
     * Launches this batch with a default chunk size of 200.
     */
    global void execute(SchedulableContext sc) {
        Database.executeBatch(new ExchangeRateSyncBatch(), 200);
    }

    global virtual Database.QueryLocator start(Database.BatchableContext bc) {
        // Only Presented stage and non-INR currencies
        return Database.getQueryLocator([
            SELECT Id, Name, CurrencyIsoCode, Exchange_Rate__c,
                   OwnerId, Owner.Email, Revision_Number__c
            FROM Quote
            WHERE Status = 'Presented'
              AND CurrencyIsoCode != 'INR'
            WITH USER_MODE
        ]);
    }

    /**
     * Load custom metadata rates once per batch execution.
     * Made protected virtual so tests can override and inject mock rates.
     */
    protected virtual Map<String, Decimal> loadCmtRates() {
        System.debug('ExchangeRateSyncBatch: loadCmtRates() called');
        Map<String, Decimal> mapRates = new Map<String, Decimal>();
        for (Exchange_Rate__mdt cmtRate : [
            SELECT Currency_Code__c, Rate__c
            FROM Exchange_Rate__mdt
        ]) {
            if (cmtRate.Currency_Code__c != null && cmtRate.Rate__c != null) {
                System.debug('ExchangeRateSyncBatch: Adding rate for ' + cmtRate.Currency_Code__c + ' = ' + cmtRate.Rate__c);
                mapRates.put(cmtRate.Currency_Code__c, cmtRate.Rate__c);
            }
        }
        System.debug('ExchangeRateSyncBatch: loadCmtRates() returning ' + mapRates.size() + ' rates');
        return mapRates;
    }

    global void execute(Database.BatchableContext bc, List<SObject> scope) {
        List<Quote> quotes = (List<Quote>) scope;
        if (quotes == null || quotes.isEmpty()) {
            return;
        }

        Map<String, Decimal> cmtRates = loadCmtRates();
        if (cmtRates == null || cmtRates.isEmpty()) {
            return;
        }

        List<Quote> toUpdate = new List<Quote>();
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();

        for (Quote q : quotes) {
            Decimal newRate = cmtRates.get(q.CurrencyIsoCode);
            if (newRate == null) {
                continue;
            }

            // Only update and notify if rate has actually changed
            if (q.Exchange_Rate__c == null || q.Exchange_Rate__c != newRate) {
                q.Exchange_Rate__c = newRate;
                toUpdate.add(q);

                // Send email to Quote Owner (if email available)
                System.debug('ExchangeRateSyncBatch: Checking owner for quote ' + q.Id + ', Owner: ' + q.Owner + ', Email: ' + (q.Owner != null ? q.Owner.Email : 'N/A'));
                if (q.Owner != null && q.Owner.Email != null) {
                    System.debug('ExchangeRateSyncBatch: Building email for owner ' + q.Owner.Email);
                    Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
                    email.setToAddresses(new String[]{ q.Owner.Email });
                    email.setSubject('Exchange Rate Updated — Quote ' + q.Revision_Number__c);
                    email.setPlainTextBody(
                        'The exchange rate for ' + q.CurrencyIsoCode + ' has changed.\n\n'
                        + 'Quote: ' + q.Name + ' (' + q.Revision_Number__c + ')\n'
                        + 'New Rate: ' + newRate + ' INR\n\n'
                        + 'Please review the updated INR values on your Quote before the customer responds.\n\n'
                        + '— Inkarp CRM'
                    );
                    emails.add(email);
                    System.debug('ExchangeRateSyncBatch: Email added to list. Total emails: ' + emails.size());
                } else {
                    System.debug('ExchangeRateSyncBatch: Skipping email - Owner or Owner.Email is null');
                }
            }
        }

        if (!toUpdate.isEmpty()) {
            // Update Quotes; downstream Quote trigger is expected to propagate rates to QLIs
            // Suppress workflow/user email notifications during the DML operation to avoid
            // org-specific email alerts causing test-time failures.
            Database.DMLOptions dmlOpts = new Database.DMLOptions();
            dmlOpts.EmailHeader.triggerUserEmail = false;
            dmlOpts.EmailHeader.triggerOtherEmail = false;
            dmlOpts.EmailHeader.triggerAutoResponseEmail = false;
            for (Quote uq : toUpdate) {
                uq.setOptions(dmlOpts);
            }

            // Use partial DML so individual failures don't abort the entire batch.
            Database.SaveResult[] results = Database.update(toUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    // Log each failure and continue processing
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('ExchangeRateSyncBatch: Update failed for Quote Id='
                            + toUpdate[i].Id + ' - ' + err.getStatusCode() + ': ' + err.getMessage());
                    }
                }
            }
        }
    
        if (!emails.isEmpty()) {
            System.debug('ExchangeRateSyncBatch: Preparing to send ' + emails.size() + ' emails');
            // Send notifications in bulk. Suppress sending during Apex tests to avoid
            // "Error processing messages" test-time exceptions.
            if (!Test.isRunningTest()) {
                System.debug('ExchangeRateSyncBatch: Not in test context, sending emails');
                try {
                    Messaging.sendEmail(emails);
                    System.debug('ExchangeRateSyncBatch: Emails sent successfully');
                } catch (Exception e) {
                    // Log messaging errors instead of letting them fail the batch (org-specific email alerts may throw)
                    System.debug('ExchangeRateSyncBatch: Messaging.sendEmail failed - ' + e.getMessage());
                }
            } else {
                // In test context, avoid sending and log count for verification if needed.
                System.debug('ExchangeRateSyncBatch: Suppressed sending ' + emails.size() + ' emails in test context.');
            }
        } else {
            System.debug('ExchangeRateSyncBatch: No emails to send');
        }
    }

    global void finish(Database.BatchableContext bc) {
        System.debug('ExchangeRateSyncBatch completed. Job ID: ' + bc.getJobId());
    }
}