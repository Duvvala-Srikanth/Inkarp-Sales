trigger OpportunityLineItemTriggerForAllPrincipalNames on OpportunityLineItem (after insert, after update, after delete) {
    

    Set<Id> opportunityIds = new Set<Id>();

    if (Trigger.isInsert || Trigger.isUpdate) {
        for (OpportunityLineItem oli : Trigger.new) {
            if (oli.OpportunityId != null) {
                opportunityIds.add(oli.OpportunityId);
            }
        }
    }

    if (Trigger.isDelete) {
        for (OpportunityLineItem oli : Trigger.old) {
            if (oli.OpportunityId != null) {
                opportunityIds.add(oli.OpportunityId);
            }
        }
    }

    if (opportunityIds.isEmpty()) return;

    // ✅ Query All_Principals__c to avoid SObjectException
    List<Opportunity> oppsToUpdate = [
        SELECT Id,
               All_Principals__c,
               (SELECT Principal_Name__c FROM OpportunityLineItems)
        FROM Opportunity
        WHERE Id IN :opportunityIds
    ];

    List<Opportunity> updates = new List<Opportunity>();

    for (Opportunity opp : oppsToUpdate) {
        Set<String> principalNames = new Set<String>();

        for (OpportunityLineItem oli : opp.OpportunityLineItems) {
            if (oli.Principal_Name__c != null) {
                principalNames.add(oli.Principal_Name__c.trim());
            }
        }

        List<String> sortedNames = new List<String>(principalNames);
        sortedNames.sort();
        String joinedNames = String.join(sortedNames, ', ');

        // ✅ Truncate to avoid STRING_TOO_LONG error (Text field max = 254)
        joinedNames = joinedNames.length() > 254 ? joinedNames.substring(0, 254) : joinedNames;

        // ✅ Only update if value actually changed
        if (opp.All_Principals__c != joinedNames) {
            opp.All_Principals__c = joinedNames;
            updates.add(opp);
        }
    }

    if (!updates.isEmpty()) {
        try {
            update updates;
        } catch (DmlException e) {
            for (Integer i = 0; i < e.getNumDml(); i++) {
                System.debug('Failed Opportunity ID: ' + updates[i].Id);
                System.debug('DML Error: ' + e.getDmlMessage(i));
            }
            throw e;
        }
    }
}