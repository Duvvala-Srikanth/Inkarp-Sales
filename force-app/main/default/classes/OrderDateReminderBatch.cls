/**
 * Batch: runs daily, finds Orders where any tracked date field is exactly
 * 7 days or 1 day away, creates Tasks for Owner + Owner.Manager and sends emails.
 *
 * Tracked fields:
 *   BG_Collection_target_date__c
 *   EMD_Collection_target_date__c
 *   Collection_Target_Date__c
 *   Payment_Followup_Date__c
 */
public class OrderDateReminderBatch implements Database.Batchable<SObject>, Database.Stateful {

    private static final Set<Integer> REMINDER_DAYS = new Set<Integer>{ 7, 1 };

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Date today = Date.today();
        Date d1  = today.addDays(1);
        Date d7  = today.addDays(7);

        return Database.getQueryLocator([
            SELECT Id, Name, OrderNumber, OwnerId,
                   Owner.Name, Owner.Email,
                   Checklist_Reference__c,
                   BG_Collection_target_date__c,
                   EMD_Collection_target_date__c,
                   Collection_Target_Date__c,
                   Payment_Followup_Date__c
            FROM Order
            WHERE Status != 'Cancelled'
            AND (
                BG_Collection_target_date__c  = :d1 OR BG_Collection_target_date__c  = :d7 OR
                EMD_Collection_target_date__c = :d1 OR EMD_Collection_target_date__c = :d7 OR
                Collection_Target_Date__c     = :d1 OR Collection_Target_Date__c     = :d7 OR
                Payment_Followup_Date__c      = :d1 OR Payment_Followup_Date__c      = :d7
            )
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Order> orders) {
        Date today = Date.today();

        // Collect Owner IDs to fetch their managers in one query
        Set<Id> ownerIds = new Set<Id>();
        for (Order ord : orders) ownerIds.add(ord.OwnerId);

        Map<Id, User> userMap = new Map<Id, User>([
            SELECT Id, Name, Email, ManagerId, Manager.Name, Manager.Email
            FROM User WHERE Id IN :ownerIds
        ]);

        List<Task> tasks = new List<Task>();
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();

        Map<String, String> fieldLabels = new Map<String, String>{
            'BG_Collection_target_date__c'  => 'BG Collection Target Date',
            'EMD_Collection_target_date__c' => 'EMD Collection Target Date',
            'Collection_Target_Date__c'     => 'Collection Target Date',
            'Payment_Followup_Date__c'      => 'Payment Follow-up Date'
        };

        for (Order ord : orders) {
            String orderRef = String.isNotBlank(ord.Checklist_Reference__c)
                ? ord.Checklist_Reference__c : ord.OrderNumber;

            User owner = userMap.get(ord.OwnerId);

            for (String field : fieldLabels.keySet()) {
                Date fieldDate = (Date) ord.get(field);
                if (fieldDate == null) continue;

                Integer daysAway = today.daysBetween(fieldDate);
                if (!REMINDER_DAYS.contains(daysAway)) continue;

                String label     = fieldLabels.get(field);
                String daysLabel = daysAway == 1 ? 'Tomorrow' : 'In 7 Days';
                String subject   = '[Reminder] ' + label + ' ' + daysLabel + ' – ' + orderRef;
                String body      = 'Sales Order: ' + orderRef + '\n'
                                 + label + ': ' + fieldDate.format() + '\n'
                                 + 'Days remaining: ' + daysAway + '\n\n'
                                 + 'Please take necessary action.';

                // ── Tasks for Owner (Sales Manager) ──
                tasks.add(makeTask(ord.Id, ord.OwnerId, subject, fieldDate, body));

                // ── Tasks for Owner's Manager (Branch Manager) ──
                if (owner != null && owner.ManagerId != null) {
                    tasks.add(makeTask(ord.Id, owner.ManagerId, subject, fieldDate, body));
                }

                // ── Emails ──
                if (owner != null && String.isNotBlank(owner.Email)) {
                    emails.add(makeEmail(owner.Email, owner.Name, subject, body));
                }
                if (owner != null && owner.ManagerId != null
                        && String.isNotBlank(owner.Manager.Email)) {
                    emails.add(makeEmail(owner.Manager.Email, owner.Manager.Name, subject, body));
                }
            }
        }

        if (!tasks.isEmpty())  insert tasks;
        if (!emails.isEmpty()) Messaging.sendEmail(emails, false);
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('OrderDateReminderBatch completed.');
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private static Task makeTask(Id whatId, Id ownerId, String subject, Date dueDate, String description) {
        Task t = new Task();
        t.WhatId      = whatId;
        t.OwnerId     = ownerId;
        t.Subject     = subject;
        t.ActivityDate = dueDate;
        t.Description = description;
        t.Status      = 'Not Started';
        t.Priority    = 'High';
        t.Type        = 'Reminder';
        return t;
    }

    private static Messaging.SingleEmailMessage makeEmail(
        String toAddress, String toName, String subject, String body
    ) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new List<String>{ toAddress });
        mail.setSubject(subject);
        mail.setPlainTextBody(body);
        mail.setSaveAsActivity(false);
        return mail;
    }
}