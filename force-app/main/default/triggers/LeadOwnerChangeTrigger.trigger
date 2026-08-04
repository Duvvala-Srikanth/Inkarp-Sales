trigger LeadOwnerChangeTrigger on Lead (after update) {
    // RETIRED: All lead assignment notifications are handled by LeadAssignmentNotificationTrigger
    //          and LeadAssignmentNotificationHandler. This trigger is intentionally no-op to
    //          avoid duplicate emails.
    return;
}