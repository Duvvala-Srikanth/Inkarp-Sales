public without sharing class LeadOwnerReassigner {

    public static void reassign(List<Lead> leads) {
        // Re-fetch the leads to get current (potentially overwritten) OwnerId
        Set<Id> leadIds = new Set<Id>();
        for (Lead ld : leads) leadIds.add(ld.Id);

        // Get CMT mappings
        List<Branch_Place_of_Supply__mdt> listCmt = BranchPlaceOfSupplySelector.getAll();
        Map<String, Id> mapCityToUserId    = new Map<String, Id>();
        Map<String, Id> mapCompanyToUserId = new Map<String, Id>();

        for (Branch_Place_of_Supply__mdt cmt : listCmt) {
            if (!String.isBlank(cmt.CompanyName__c) && !String.isBlank(cmt.SalesManagerUserId__c)) {
                mapCompanyToUserId.put(cmt.CompanyName__c.toLowerCase(), (Id)cmt.SalesManagerUserId__c);
            } else if (!String.isBlank(cmt.City__c) && !String.isBlank(cmt.SalesManagerUserId__c)) {
                mapCityToUserId.put(cmt.City__c, (Id)cmt.SalesManagerUserId__c);
            }
        }

        List<Lead> toUpdate = new List<Lead>();

        for (Lead ld : leads) {
            Id newOwnerId = null;

            // Company match first
            if (!String.isBlank(ld.OwnerId.getSObjectType().getDescribe().getName())) {
                // use the lead's company from the trigger context — re-query to be safe
            }
        }

        // Re-query leads to get fresh data after Web-to-Lead processing
        List<Lead> freshLeads = [
            SELECT Id, OwnerId, Company, Place_of_Supply__c, LeadSource
            FROM Lead
            WHERE Id IN :leadIds
        ];

        for (Lead ld : freshLeads) {
            if (ld.LeadSource != 'Website' || String.isBlank(ld.Place_of_Supply__c)) continue;

            Id newOwnerId = null;

            // Company match first
            if (!String.isBlank(ld.Company) && !mapCompanyToUserId.isEmpty()) {
                String companyLower = ld.Company.toLowerCase();
                for (String key : mapCompanyToUserId.keySet()) {
                    if (companyLower.contains(key)) {
                        newOwnerId = mapCompanyToUserId.get(key);
                        break;
                    }
                }
            }

            // City fallback
            if (newOwnerId == null) {
                newOwnerId = mapCityToUserId.get(ld.Place_of_Supply__c);
            }

            // Only update if owner needs to change
            if (newOwnerId != null && ld.OwnerId != newOwnerId) {
                toUpdate.add(new Lead(Id = ld.Id, OwnerId = newOwnerId));
            }
        }

        if (!toUpdate.isEmpty()) {
            try {
                update toUpdate;
            } catch (Exception ex) {
                System.debug(LoggingLevel.ERROR, 'LeadOwnerReassigner failed: ' + ex.getMessage());
            }
        }
    }
}