public with sharing class RelatedVendorTriggerHandler {
    public static void handle() {
        if (Trigger.isAfter) {
            if (Trigger.isInsert) {
                LeadSharingService.syncShares(
                    (List<Related_Vendor__c>) Trigger.new, 
                    null, 
                    'after insert'
                );
                OpportunityShareService.syncShares(
                    (List<Related_Vendor__c>) Trigger.new,  // ← cast added
                    null, 
                    false
                );
            }
            if (Trigger.isUpdate) {
                LeadSharingService.syncShares(
                    (List<Related_Vendor__c>) Trigger.new, 
                    (List<Related_Vendor__c>) Trigger.old, 
                    'after update'
                );
                OpportunityShareService.syncShares(
                    (List<Related_Vendor__c>) Trigger.new,  // ← cast added
                    (Map<Id, Related_Vendor__c>) Trigger.oldMap, // ← cast added
                    false
                );
            }
            if (Trigger.isDelete) {
                LeadSharingService.syncShares(
                    null, 
                    (List<Related_Vendor__c>) Trigger.old, 
                    'after delete'
                );
                OpportunityShareService.syncShares(
                    null,
                    (Map<Id, Related_Vendor__c>) Trigger.oldMap, // ← cast added
                    true
                );
            }
        }
    }
}