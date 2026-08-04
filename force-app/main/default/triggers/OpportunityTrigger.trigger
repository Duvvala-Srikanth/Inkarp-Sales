trigger OpportunityTrigger on Opportunity (before insert, before update) {
    profile adminprofile=[select id, Name from profile where Name='System Administrator' Limit 1];
    if (UserInfo.getprofileId()==adminProfile.Id){
        return ;// if it is admin skip duplicate check
    }
    if (trigger.isinsert && trigger.isbefore){
    OpportunityTriggerHandler.handleDuplicateCheck(Trigger.new,true);
    }
    if (trigger.isUpdate && trigger.isbefore){
        // WARN — alert user but allow save for data correction scenarios
        // Exclude records whose own existing key would cause a false positive
        List<Opportunity> oppstoCheck = new List<Opportunity>();
        for (Opportunity opp:Trigger.new) {
            Opportunity oldOpp = Trigger.oldMap.get(opp.Id);
            // Only check if a duplicate relevant field actually changed
            if (opp.AccountId       != oldOpp.AccountId       ||
                opp.Vendor__c       != oldOpp.Vendor__c       ||
                opp.Owner_Branch__c != oldOpp.Owner_Branch__c) {
                oppsToCheck.add(opp);
            }
        }
        if (!oppsToCheck.isEmpty()) {
            OpportunityTriggerHandler.handleDuplicateCheck(oppsToCheck, false);
        }
    }
}