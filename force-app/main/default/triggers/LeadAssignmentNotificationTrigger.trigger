trigger LeadAssignmentNotificationTrigger on Lead (after insert, after update) {
    LeadAssignmentNotificationHandler.handleLeadAssignment(
        Trigger.new,
        Trigger.isUpdate ? Trigger.oldMap : null
    );
}