/**
 * TempVisitScheduler
 * Runs every 24 hours via Scheduled Apex.
 * Re-triggers:
 *   - Rejected records → reset to Pending → re-submit for approval
 *   - Pending records stuck >24h → re-submit for approval
 *
 * Schedule with:
 *   System.schedule('TempVisit 24hr Retry', '0 0 2 * * ?', new TempVisitScheduler());
 */
public class TempVisitScheduler implements Schedulable {

    public void execute(SchedulableContext sc) {
        resubmitRejected();
        resubmitStuckPending();
    }

    // ── Rejected → reset to Pending → re-submit ───────────────────────────

    private void resubmitRejected() {
        List<Temp_Customer_Visit__c> rejected = [
            SELECT Id, Status__c, Sales_Manager__c
            FROM   Temp_Customer_Visit__c
            WHERE  Status__c = 'Rejected'
        ];

        if (rejected.isEmpty()) return;

        // Reset to Pending so entry criteria pass
        for (Temp_Customer_Visit__c t : rejected) {
            t.Status__c       = 'Pending';
            t.Submitted_Date__c = DateTime.now();
        }
        update rejected;

        // Re-submit each one for approval
        for (Temp_Customer_Visit__c t : rejected) {
            try {
                Approval.ProcessSubmitRequest req =
                    new Approval.ProcessSubmitRequest();
                req.setObjectId(t.Id);
                req.setSkipEntryCriteria(true);
                if (t.Sales_Manager__c != null) {
                    req.setNextApproverIds(
                        new List<Id>{ t.Sales_Manager__c });
                }
                req.setComments(
                    'Auto re-triggered after rejection (24h retry).');
                Approval.process(req);
            } catch (Exception e) {
                System.debug('Re-submit failed for ' + t.Id
                    + ': ' + e.getMessage());
            }
        }
    }

    // ── Pending stuck >24h → re-submit (handles missed approvals) ────────

    private void resubmitStuckPending() {
        DateTime cutoff = DateTime.now().addHours(-24);

        List<Temp_Customer_Visit__c> stuck = [
            SELECT Id, Sales_Manager__c
            FROM   Temp_Customer_Visit__c
            WHERE  Status__c      = 'Pending'
            AND    Submitted_Date__c <= :cutoff
        ];

        if (stuck.isEmpty()) return;

        for (Temp_Customer_Visit__c t : stuck) {
            try {
                // Recall any existing pending approval first
                List<ProcessInstance> existing = [
                    SELECT Id
                    FROM   ProcessInstance
                    WHERE  TargetObjectId = :t.Id
                    AND    Status = 'Pending'
                    LIMIT  1
                ];
                if (!existing.isEmpty()) {
                    List<ProcessInstanceWorkitem> workItems = [
                        SELECT Id FROM ProcessInstanceWorkitem
                        WHERE  ProcessInstanceId = :existing[0].Id
                        LIMIT  1
                    ];
                    if (!workItems.isEmpty()) {
                        Approval.ProcessWorkitemRequest recall =
                            new Approval.ProcessWorkitemRequest();
                        recall.setAction('Removed');
                        recall.setWorkitemId(workItems[0].Id);
                        Approval.process(recall);
                    }
                }

                // Re-submit
                Approval.ProcessSubmitRequest req =
                    new Approval.ProcessSubmitRequest();
                req.setObjectId(t.Id);
                req.setSkipEntryCriteria(true);
                if (t.Sales_Manager__c != null) {
                    req.setNextApproverIds(
                        new List<Id>{ t.Sales_Manager__c });
                }
                req.setComments('Auto re-triggered (24h pending retry).');
                Approval.process(req);

            } catch (Exception e) {
                System.debug('Stuck pending re-submit failed for '
                    + t.Id + ': ' + e.getMessage());
            }
        }
    }
}