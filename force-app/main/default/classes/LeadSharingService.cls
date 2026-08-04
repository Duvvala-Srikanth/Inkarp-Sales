public without sharing class LeadSharingService {
    /**
     * Synchronize LeadShare rows for affected Leads based on Related_Vendor__c selections.
     * Target state per Lead = distinct set of Account__r.Product_Owner__c Users across all Related_Vendor__c for that Lead.
     * Inserts missing Manual shares and deletes Manual shares not in target.
     *
     * @param newRecords  Trigger.new (for insert/update), or null for delete
     * @param oldRecords  Trigger.old (for update/delete), or null for insert
     * @param triggerOperation String descriptor for logging (optional)
     */
    public static void syncShares(List<Related_Vendor__c> newRecords, List<Related_Vendor__c> oldRecords, String triggerOperation) {
        System.debug('LeadSharingService: syncShares');
        // Step 1: Collect affected Lead Ids (from both new and old)
        Set<Id> setLeadIds = new Set<Id>();
        if (newRecords != null) {
            for (Related_Vendor__c rv : newRecords) {
                if (rv != null && rv.Lead__c != null) {
                    setLeadIds.add(rv.Lead__c);
                }
            }
        }
        if (oldRecords != null) {
            for (Related_Vendor__c rv : oldRecords) {
                if (rv != null && rv.Lead__c != null) {
                    setLeadIds.add(rv.Lead__c);
                }
            }
        }
        if (setLeadIds.isEmpty()) {
            return;
        }

        // Step 2: Re-query ALL Related_Vendor__c for affected Leads (post-trigger state), include vendor owner
        List<Related_Vendor__c> listAllVendors = [
            SELECT Lead__c, Account__c, Account__r.Product_Owner__c, Account__r.Product_Owner2__c
            FROM Related_Vendor__c
            WHERE Lead__c IN :setLeadIds
            AND (Account__r.Product_Owner__c != null OR Account__r.Product_Owner2__c != null)
        ];

        // Step 3: Build target Map<Id, Set<Id>> of LeadId -> Product Owner Users
        Map<Id, Set<Id>> mapLeadToOwners = new Map<Id, Set<Id>>();
        for (Related_Vendor__c rvAll : listAllVendors) {
            if (rvAll.Lead__c == null || rvAll.Account__r == null) {
                continue;
            }
            if (!mapLeadToOwners.containsKey(rvAll.Lead__c)) {
                mapLeadToOwners.put(rvAll.Lead__c, new Set<Id>());
            }
            if (rvAll.Account__r.Product_Owner__c != null) {
                mapLeadToOwners.get(rvAll.Lead__c).add(rvAll.Account__r.Product_Owner__c);
            }
            if (rvAll.Account__r.Product_Owner2__c != null) {
                mapLeadToOwners.get(rvAll.Lead__c).add(rvAll.Account__r.Product_Owner2__c);
            }
            
        }

        // Step 4: Query existing Manual LeadShare rows for affected Leads
        Map<String, LeadShare> mapExistingShareByKey = new Map<String, LeadShare>();
        for (LeadShare ls : [
            SELECT Id, LeadId, UserOrGroupId, LeadAccessLevel, RowCause
            FROM LeadShare
            WHERE LeadId IN :setLeadIds
            AND RowCause = 'Manual'
        ]) {
            String key = ls.LeadId + '|' + String.valueOf(ls.UserOrGroupId);
            mapExistingShareByKey.put(key, ls);
        }

        // Step 5: Compute inserts (target NOT in existing)
        List<LeadShare> listToInsert = new List<LeadShare>();
        Set<String> setTargetKeys = new Set<String>();
        for (Id idLead : mapLeadToOwners.keySet()) {
            Set<Id> setOwners = mapLeadToOwners.get(idLead);
            for (Id idOwner : setOwners) {
                String key = idLead + '|' + String.valueOf(idOwner);
                setTargetKeys.add(key);
                if (!mapExistingShareByKey.containsKey(key)) {
                    LeadShare lsNew = new LeadShare();
                    lsNew.LeadId = idLead;
                    lsNew.UserOrGroupId = idOwner;
                    lsNew.LeadAccessLevel = 'Read';
                    // Explicitly set RowCause to Manual for consistency with delete filter
                    lsNew.RowCause = Schema.LeadShare.RowCause.Manual;
                    listToInsert.add(lsNew);
                }
            }
        }

        // Step 6: Compute deletes (existing NOT in target)
        List<LeadShare> listToDelete = new List<LeadShare>();
        for (String keyExist : mapExistingShareByKey.keySet()) {
            if (!setTargetKeys.contains(keyExist)) {
                listToDelete.add(mapExistingShareByKey.get(keyExist));
            }
        }

        // Step 7: Bulk DML (partial success to avoid blocking trigger on individual failures)
        if (!listToInsert.isEmpty()) {
            List<Database.SaveResult> insResults = Database.insert(listToInsert, false);
            for (Integer i = 0; i < insResults.size(); i++) {
                if (!insResults[i].isSuccess()) {
                    for (Database.Error err : insResults[i].getErrors()) {
                        System.debug(LoggingLevel.ERROR, 'LeadShare insert error: ' + err.getMessage());
                    }
                }
            }
        }
        if (!listToDelete.isEmpty()) {
            List<Database.DeleteResult> delResults = Database.delete(listToDelete, false);
            for (Integer i = 0; i < delResults.size(); i++) {
                if (!delResults[i].isSuccess()) {
                    for (Database.Error err : delResults[i].getErrors()) {
                        System.debug(LoggingLevel.ERROR, 'LeadShare delete error: ' + err.getMessage());
                    }
                }
            }
        }
    }
    
    
    
    
    
    
    // 24-07-2026 K.siva Prasad add to escape manual vendor update
    
    /*
* Called from the Account trigger when Product Owner 1
* or Product Owner 2 changes.
*
* Related_Vendor__c records are only queried.
* They are not updated.
*/
    public static void syncFromAccountChanges(
        Map<Id, Account> newAccountMap,
        Map<Id, Account> oldAccountMap
    ) {
        if (
            newAccountMap == null ||
            oldAccountMap == null
        ) {
            return;
        }
        
        Set<Id> changedAccountIds = new Set<Id>();
        
        /*
* Find Accounts where either Product Owner field changed.
*/
        for (Id accountId : newAccountMap.keySet()) {
            Account newAccount =
                newAccountMap.get(accountId);
            
            Account oldAccount =
                oldAccountMap.get(accountId);
            
            if (
                newAccount == null ||
                oldAccount == null
            ) {
                continue;
            }
            
            Boolean productOwner1Changed =
                newAccount.Product_Owner__c !=
                oldAccount.Product_Owner__c;
            
            Boolean productOwner2Changed =
                newAccount.Product_Owner2__c !=
                oldAccount.Product_Owner2__c;
            
            if (
                productOwner1Changed ||
                productOwner2Changed
            ) {
                changedAccountIds.add(accountId);
            }
        }
        
        if (changedAccountIds.isEmpty()) {
            return;
        }
        
        /*
* Find Related Vendor records connected to the
* changed Vendor Accounts.
*
* No Related_Vendor__c update is performed.
*/
        List<Related_Vendor__c> relatedVendorRecords = [
            SELECT
            Id,
            Lead__c,
            Account__c
            FROM Related_Vendor__c
            WHERE Account__c IN :changedAccountIds
            AND Lead__c != null
        ];
        
        if (relatedVendorRecords.isEmpty()) {
            return;
        }
        
        /*
* Reuse the existing Lead sharing method.
*/
        syncShares(
            relatedVendorRecords,
            null,
            'Account Product Owner update'
        );
    }

}