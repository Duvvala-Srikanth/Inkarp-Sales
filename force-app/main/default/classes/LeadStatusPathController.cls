public with sharing class LeadStatusPathController {

    private static final Set<String> STAGE_PREPARATION_STATUSES = new Set<String>{
        'On Hold',
        'Disqualified',
        'Closed - Not Converted'
    };

    public class StatusUpdateResult {
        @AuraEnabled public Id leadId;
        @AuraEnabled public String previousStatus;
        @AuraEnabled public String currentStatus;
    }

    @AuraEnabled
    public static StatusUpdateResult updateLeadStatus(Id leadId, String targetStatus) {
        if (leadId == null) {
            throw new AuraHandledException('Lead Id is required.');
        }
        if (String.isBlank(targetStatus)) {
            throw new AuraHandledException('Target status is required.');
        }

        Lead leadRecord = [
            SELECT Id, Status, IsConverted, Conversion_Approval_Status__c
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        String previousStatus = leadRecord.Status;

        if (previousStatus == targetStatus) {
            StatusUpdateResult unchanged = new StatusUpdateResult();
            unchanged.leadId = leadRecord.Id;
            unchanged.previousStatus = previousStatus;
            unchanged.currentStatus = previousStatus;
            return unchanged;
        }

        try {
            Lead updateLead = new Lead(
                Id = leadRecord.Id,
                Status = targetStatus
            );

            if (shouldResetStagePreparationApproval(previousStatus, targetStatus, leadRecord.Conversion_Approval_Status__c)) {
                updateLead.Conversion_Approval_Status__c = null;
            }

            update updateLead;
        } catch (DmlException ex) {
            throw new AuraHandledException(extractDmlMessage(ex));
        }

        Lead refreshedLead = [
            SELECT Id, Status
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        StatusUpdateResult result = new StatusUpdateResult();
        result.leadId = refreshedLead.Id;
        result.previousStatus = previousStatus;
        result.currentStatus = refreshedLead.Status;
        return result;
    }

    private static String extractDmlMessage(DmlException ex) {
        if (ex.getNumDml() > 0) {
            String firstMessage = ex.getDmlMessage(0);
            if (String.isNotBlank(firstMessage)) {
                return firstMessage;
            }
        }
        return ex.getMessage();
    }

    private static Boolean shouldResetStagePreparationApproval(
        String previousStatus,
        String targetStatus,
        String approvalStatus
    ) {
        if (!STAGE_PREPARATION_STATUSES.contains(targetStatus)) {
            return false;
        }

        if (previousStatus == targetStatus) {
            return false;
        }

        if (STAGE_PREPARATION_STATUSES.contains(previousStatus)) {
            return approvalStatus != 'Approved';
        }

        return String.isNotBlank(approvalStatus);
    }
}