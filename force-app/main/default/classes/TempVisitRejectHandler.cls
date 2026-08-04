/**
 * TempVisitRejectHandler
 * Called by a Record-Triggered Flow when Temp_Customer_Visit__c
 * Status__c changes to 'Rejected'.
 * Reads the latest approval step comments and sends email to manager.
 */
public with sharing class TempVisitRejectHandler {

    public class Request {
        @InvocableVariable(label='Temp Customer Visit Id' required=true)
        public Id recordId;

        // Flow passes the rejection comments from the approval step
        @InvocableVariable(label='Rejection Comments')
        public String comments;
    }

    @InvocableMethod(
        label='Reject Temp Customer Visit'
        description='Saves rejection comments and emails the sales manager'
    )
    public static void handleRejection(List<Request> requests) {
        for (Request req : requests) {
            rejectAndNotify(req.recordId, req.comments);
        }
    }

    private static void rejectAndNotify(Id tempId, String comments) {
        Temp_Customer_Visit__c tmp = [
            SELECT Id, Account_Name__c, Status__c,
                   OwnerId, Sales_Manager__c, Rejection_Comments__c
            FROM   Temp_Customer_Visit__c
            WHERE  Id = :tempId
        ];

        // If comments not passed from Flow, read from the latest approval step
        if (String.isBlank(comments)) {
            comments = getLatestApprovalComments(tempId);
        }

        tmp.Status__c             = 'Rejected';
        tmp.Rejection_Comments__c = String.isNotBlank(comments)
                                      ? comments
                                      : 'No comments provided.';
        update tmp;

        // ── Resolve users for email ───────────────────────────────────────────
        Set<Id> userIds = new Set<Id>();
        if (tmp.OwnerId        != null) userIds.add(tmp.OwnerId);
        if (tmp.Sales_Manager__c != null) userIds.add(tmp.Sales_Manager__c);
        if (userIds.isEmpty()) return;

        Map<Id, User> userMap = new Map<Id, User>([
            SELECT Id, Name, Email FROM User WHERE Id IN :userIds
        ]);

        User owner = userMap.get(tmp.OwnerId);
        User mgr   = userMap.get(tmp.Sales_Manager__c);

        if (owner == null) return;   // nothing to send if no owner email

        try {
            String htmlBody =
                '<p>Dear ' + owner.Name + ',</p>'
                + '<p>The new account request for <strong>'
                + tmp.Account_Name__c
                + '</strong> has been <span style="color:#c23934;">'
                + '<strong>Rejected</strong></span> by the central team.</p>'
                + '<p><strong>Rejection Comments:</strong><br/>'
                + tmp.Rejection_Comments__c.replace('\n', '<br/>') + '</p>'
                + '<p>Please review the information and resubmit. '
                + 'The system will automatically re-trigger this request '
                + 'for approval every 24 hours until it is resolved.</p>'
                + '<p><strong>Record ID:</strong> ' + tmp.Id + '</p>'
                + '<p>Thank you.</p>';

            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(new List<String>{ owner.Email });

            // CC the Sales Manager if different from the record owner
            if (mgr != null && mgr.Id != owner.Id) {
                mail.setCcAddresses(new List<String>{ mgr.Email });
            }

            mail.setSubject(
                'Action Required: Customer Visit Request Rejected – '
                + tmp.Account_Name__c);
            mail.setHtmlBody(htmlBody);

            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
        } catch (Exception e) {
            System.debug('Rejection email failed: ' + e.getMessage());
        }
    }

    // Reads the latest rejection comments from the approval process steps
    private static String getLatestApprovalComments(Id recordId) {
        List<ProcessInstanceStep> steps = [
            SELECT   Id, Comments, StepStatus, CreatedDate
            FROM     ProcessInstanceStep
            WHERE    ProcessInstance.TargetObjectId = :recordId
            AND      StepStatus = 'Rejected'
            ORDER BY CreatedDate DESC
            LIMIT    1
        ];
        return steps.isEmpty() ? '' : steps[0].Comments;
    }
}