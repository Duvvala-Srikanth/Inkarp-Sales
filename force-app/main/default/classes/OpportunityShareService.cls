public without sharing class OpportunityShareService {
    
    public static void syncShares(
        List<Related_Vendor__c> newList,
        Map<Id, Related_Vendor__c> oldMap,
        Boolean isDelete
    ) {
        // Step 1: Collect affected Opportunity Ids
        Set<Id> oppIds = new Set<Id>();
        List<Related_Vendor__c> sourceList =
            (newList != null) ? newList : oldMap.values();
        
        for (Related_Vendor__c rv : sourceList) {
            if (rv.Opportunity__c != null) oppIds.add(rv.Opportunity__c);
        }
        // Also collect from oldMap on update — Opportunity__c may have
        // been set previously on old records we need to clean up
        if (oldMap != null) {
            for (Related_Vendor__c rv : oldMap.values()) {
                if (rv.Opportunity__c != null) oppIds.add(rv.Opportunity__c);
            }
        }
        if (oppIds.isEmpty()) return;
        
        // Step 2: Re-query post-trigger state — mirror LeadSharingService pattern
        // Uses Product_Owner__c (confirmed in org via KAN-140)
        // TODO: Switch to Account__r.Product_Manager_Group__c when KAN-157 field is created
        List<Related_Vendor__c> allVendors = [
            SELECT Opportunity__c, Account__r.Product_Owner__c, Account__r.Product_Owner2__c
            FROM Related_Vendor__c
            WHERE Opportunity__c IN :oppIds
            AND (Account__r.Product_Owner__c != null OR Account__r.Product_Owner2__c != null)
        ];
        
        // Step 3: Build target state — oppId → Set<UserId>
        Map<Id, Set<Id>> oppToOwners = new Map<Id, Set<Id>>();
        for (Related_Vendor__c rv : allVendors) {
            if (!oppToOwners.containsKey(rv.Opportunity__c)) {
                oppToOwners.put(rv.Opportunity__c, new Set<Id>());
            }
            if (rv.Account__r.Product_Owner__c != null) {
                oppToOwners.get(rv.Opportunity__c)
                    .add(rv.Account__r.Product_Owner__c);
            }
            
            if (rv.Account__r.Product_Owner2__c != null) {
                oppToOwners.get(rv.Opportunity__c)
                    .add(rv.Account__r.Product_Owner2__c);
            }
        }
        
        // Step 4: Query existing Manual OpportunityShare records
        Map<String, OpportunityShare> existingByKey =
            new Map<String, OpportunityShare>();
        for (OpportunityShare os : [
            SELECT Id, OpportunityId, UserOrGroupId
            FROM OpportunityShare
            WHERE OpportunityId IN :oppIds
            AND RowCause = 'Manual'
        ]) {
            existingByKey.put(os.OpportunityId + '|' + os.UserOrGroupId, os);
        }
        
        // Step 5: Compute inserts
        List<OpportunityShare> toInsert = new List<OpportunityShare>();
        Set<String> targetKeys = new Set<String>();
        for (Id oppId : oppToOwners.keySet()) {
            for (Id userId : oppToOwners.get(oppId)) {
                String key = oppId + '|' + userId;
                targetKeys.add(key);
                if (!existingByKey.containsKey(key)) {
                    toInsert.add(new OpportunityShare(
                        OpportunityId          = oppId,
                        UserOrGroupId          = userId,
                        OpportunityAccessLevel = 'Read',
                        RowCause               = Schema.OpportunityShare.RowCause.Manual
                    ));
                }
            }
        }
        
        // Step 6: Compute deletes — existing shares no longer in target
        List<OpportunityShare> toDelete = new List<OpportunityShare>();
        for (String key : existingByKey.keySet()) {
            if (!targetKeys.contains(key)) {
                toDelete.add(existingByKey.get(key));
            }
        }
        
        // Step 7: DML with error logging
        if (!toInsert.isEmpty()) {
            List<Database.SaveResult> insResults = Database.insert(toInsert, false);
            for (Integer i = 0; i < insResults.size(); i++) {
                if (!insResults[i].isSuccess()) {
                    for (Database.Error err : insResults[i].getErrors()) {
                        System.debug(LoggingLevel.ERROR,
                                     'OpportunityShare insert failed: ' + err.getStatusCode()
                                     + ' — ' + err.getMessage()
                                    );
                    }
                }
            }
        }
        if (!toDelete.isEmpty()) {
            List<Database.DeleteResult> delResults = Database.delete(toDelete, false);
            for (Integer i = 0; i < delResults.size(); i++) {
                if (!delResults[i].isSuccess()) {
                    for (Database.Error err : delResults[i].getErrors()) {
                        System.debug(LoggingLevel.ERROR,
                                     'OpportunityShare delete failed: ' + err.getStatusCode()
                                     + ' — ' + err.getMessage()
                                    );
                    }
                }
            }
        }
    }
    
    /*
* Called from the Account trigger when Product Owner
* or Product Owner 2 changes.
*/
    public static void syncFromAccountChanges(
        Map<Id, Account> newAccountMap,
        Map<Id, Account> oldAccountMap
    ) {
        if (newAccountMap == null || oldAccountMap == null) {
            return;
        }
        
        Set<Id> changedAccountIds = new Set<Id>();
        
        /*
* Identify only Accounts where either Product Manager
* lookup was changed.
*/
        for (Id accountId : newAccountMap.keySet()) {
            Account newAccount = newAccountMap.get(accountId);
            Account oldAccount = oldAccountMap.get(accountId);
            
            if (newAccount == null || oldAccount == null) {
                continue;
            }
            
            Boolean productOwner1Changed =
                newAccount.Product_Owner__c !=
                oldAccount.Product_Owner__c;
            
            Boolean productOwner2Changed =
                newAccount.Product_Owner2__c !=
                oldAccount.Product_Owner2__c;
            
            if (productOwner1Changed || productOwner2Changed) {
                changedAccountIds.add(accountId);
            }
        }
        
        if (changedAccountIds.isEmpty()) {
            return;
        }
        
        /*
* Find Related Vendor records connected to the changed
* Vendor Accounts.
*
* These records are only queried; they are not updated.
*/
        List<Related_Vendor__c> relatedVendorRecords = [
            SELECT
            Id,
            Opportunity__c,
            Account__c
            FROM Related_Vendor__c
            WHERE Account__c IN :changedAccountIds
            AND Opportunity__c != null
        ];
        
        if (relatedVendorRecords.isEmpty()) {
            return;
        }
        
        /*
* Call your existing sharing method directly.
* No Related_Vendor__c DML is required.
*/
        syncShares(
            relatedVendorRecords,
            null,
            false
        );
    }
}