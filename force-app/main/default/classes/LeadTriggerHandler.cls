public with sharing class LeadTriggerHandler {
    private static Boolean isExecuting = false;
 
    public static void handle() {
        if (isExecuting) return;
        isExecuting = true;
        try {
            if (Trigger.isBefore) {
                if (Trigger.isInsert) {
                    beforeInsert((List<Lead>)Trigger.new);
                }
                if (Trigger.isUpdate) {
                    beforeUpdate((List<Lead>)Trigger.new, (Map<Id,Lead>)Trigger.oldMap);
                }
            }
            if (Trigger.isAfter) {
                if (Trigger.isInsert) {
                    afterInsert((List<Lead>)Trigger.new);
                }
            }
        } finally {
            isExecuting = false;
        }
    }
 
    private static void beforeInsert(List<Lead> listNewLeads) {
        LeadAssignmentService.assignOwners(listNewLeads, null, true, false);
    }
 
    private static void beforeUpdate(List<Lead> listNewLeads, Map<Id,Lead> mapOldLeads) {
        LeadAssignmentService.assignOwners(listNewLeads, mapOldLeads, false, true);
    }
 
    private static void afterInsert(List<Lead> listNewLeads) {
        LeadAssignmentService.trackRerouted(listNewLeads);
        LeadAssignmentService.markOwnersAssigned(listNewLeads);
    }
}