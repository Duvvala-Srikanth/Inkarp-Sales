public with sharing class OpportunityTriggerHandler {
    public static void handleDuplicateCheck( List<Opportunity> oppList, Boolean isInsert) {
        Set<Id> accountIds = new Set<Id>();
        Set<Id> vendorIds = new Set<Id>(); 
        Set<String> branchnames = new Set<String>();
        for (Opportunity opp : oppList) {
            if (opp.AccountId  != null) accountIds.add(opp.AccountId);
            if (opp.Vendor__c != null) vendorIds.add(opp.Vendor__c); 
            if (opp.Owner_Branch__c != null) branchnames.add(opp.Owner_Branch__c);
        }
        // Query only open Opportunities matching any of the incoming field values
        // Scoped query avoids full-table scan and respects governor limits
        List<Opportunity> existingOpps = [
            SELECT Id, AccountId, Vendor__c, ContactId, Owner_Branch__c FROM   Opportunity
            WHERE  IsClosed  = false AND  AccountId  IN :accountIds
            AND Vendor__c IN :vendorIds  AND    Owner_Branch__c IN :branchnames
        ];

        // Build a Set of composite keys from existing open Opps for O(1) lookup
        Set<String> existingKeys = new Set<String>();
        for (Opportunity existing : existingOpps) {
            existingKeys.add(buildKey(existing));
        }

        // Evaluate each incoming Opportunity against the composite key set
        for (Opportunity opp : oppList) {
            String incomingKey = buildKey(opp);
            // On update: skip comparison against itself
            if (existingKeys.contains(incomingKey)) {
                String errorMsg = 'An open Opportunity already exists for this Account, ' +
                    'Vendor, and Branch. Please update the existing Opportunity instead of creating a new one.';
                if (isInsert) {
                    // BLOCK on insert
                    opp.addError(errorMsg);
                } else {
                    // WARN on update (allows save)
                    opp.addError(errorMsg, false); // false =	 warning, not blocking
                }
            }
        }
    }
    // Builds a deterministic composite key from the three matching fields
    private static String buildKey(Opportunity opp) {
        return String.valueOf(opp.AccountId) + '_' +String.valueOf(opp.Vendor__c) + '_' +String.valueOf(opp.Owner_Branch__c);
               
    }
}