public with sharing class LeadAssignmentService {
    @TestVisible private static CmtProvider cmtProvider;
    @TestVisible private static Id centralQueueOverride;
 
    // Transaction-scoped: Ids of leads routed in this same transaction's BeforeInsert.
    // Only these are eligible for stomp-recovery in BeforeUpdate. Manual edits in a
    // later transaction are never present here, so they will never be re-routed.
    @TestVisible private static Set<Id> reroutedThisTxn = new Set<Id>();
 
    private static CmtProvider getProvider() {
        return (cmtProvider == null) ? new DefaultCmtProvider() : cmtProvider;
    }
 
    @TestVisible
    public static void setCmtProvider(CmtProvider provider) {
        cmtProvider = provider;
    }
 
    @TestVisible
    public static void clearCmtProvider() {
        cmtProvider = null;
    }
 
    @TestVisible
    public static void setCentralQueueIdForTest(Id idQueue) {
        centralQueueOverride = idQueue;
    }
 
    @TestVisible
    public static void clearCentralQueueIdOverride() {
        centralQueueOverride = null;
    }
 
    private static Id getCentralQueueId() {
        if (centralQueueOverride != null) {
            return centralQueueOverride;
        }
        try {
            String labelVal = String.valueOf(Label.Central_Team_Queue_Id);
            if (!String.isBlank(labelVal)) {
                String trimmed = labelVal.trim();
                if (trimmed.startsWith('00G')) {
                    return (Id) trimmed;
                } else {
                    System.debug(LoggingLevel.WARN,
                        'Central_Team_Queue_Id label is set but does not look like a Queue Id (00G…): ' + trimmed);
                }
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Central_Team_Queue_Id label read failed: ' + e.getMessage());
        }
 
        try {
            List<Group> listGrp = [
                SELECT Id FROM Group
                WHERE Type = 'Queue' AND (DeveloperName = 'CentralTeam' OR Name = 'CentralTeam')
                LIMIT 1
            ];
            if (!listGrp.isEmpty()) {
                Id qId = listGrp[0].Id;
                List<QueueSobject> qs = [
                    SELECT Id FROM QueueSobject
                    WHERE QueueId = :qId AND SobjectType = 'Lead'
                    LIMIT 1
                ];
                if (!qs.isEmpty()) {
                    return qId;
                } else {
                    System.debug(LoggingLevel.WARN,
                        'Queue CentralTeam found but it is not enabled for Lead sObject.');
                }
            } else {
                System.debug(LoggingLevel.WARN,
                    'Queue CentralTeam not found by Name/DeveloperName.');
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.WARN, 'Error resolving CentralTeam queue by name: ' + ex.getMessage());
        }
        return null;
    }
 
    public static void assignOwners(
        List<Lead> listNewLeads,
        Map<Id, Lead> mapOldLeads,
        Boolean isBeforeInsert,
        Boolean isBeforeUpdate
    ) {
        if (listNewLeads == null || listNewLeads.isEmpty()) return;
 
        // Step 1: Email leads → Central Team queue (insert only)
        // Flag is set to true here because Email leads don't need
        // stomp detection — BeforeUpdate ignores Email entirely
        if (isBeforeInsert) {
            for (Lead ld : listNewLeads) {
                if (ld.LeadSource == 'Email') {
                    Id q = getCentralQueueId();
                    if (q != null) {
                        ld.OwnerId = q;
                        ld.Already_Owner_Assigned__c = true;
                    }
                }
            }
        }
 
        // Step 2: Filter Website leads for CMT-based routing
        List<Lead> listCandidates = new List<Lead>();
        for (Lead ld : listNewLeads) {
            if (ld.LeadSource == 'Cold Calling') continue;
 
            if (ld.LeadSource == 'Website') {
                if (String.isBlank(ld.Place_of_Supply__c)) continue;
 
                if (isBeforeInsert) {
                    // Do NOT set Already_Owner_Assigned__c = true here.
                    // It will be set via markOwnersAssigned in AfterInsert.
                    // This ensures oldLd.flag = false on the stomp's
                    // BeforeUpdate, allowing systemStompedOwner to fire.
                    listCandidates.add(ld);
 
                } else if (isBeforeUpdate && mapOldLeads != null) {
                    Lead oldLd = mapOldLeads.get(ld.Id);
                    if (oldLd == null) continue;
 
                    Boolean routingFieldChanged =
                        oldLd.Company != ld.Company
                        || oldLd.Place_of_Supply__c != ld.Place_of_Supply__c
                        || oldLd.LeadSource != 'Website';
 
                    // Stomp recovery applies ONLY within the same transaction
                    // as the original insert. A manual owner change in a later
                    // transaction is never in reroutedThisTxn, so it sticks.
                    Boolean systemStompedOwner =
                        oldLd.OwnerId != ld.OwnerId
                        && reroutedThisTxn.contains(ld.Id);
 
                    if (routingFieldChanged || systemStompedOwner) {
                        listCandidates.add(ld);
                    }
                }
            }
        }
 
        if (listCandidates.isEmpty()) return;
 
        // Step 3: Bulk load CMT once
        List<Branch_Place_of_Supply__mdt> listCmt = getProvider().getAllCmt();
 
        Map<String, Id> mapCityToUserId    = new Map<String, Id>();
        Map<String, Id> mapCompanyToUserId = new Map<String, Id>();
 
        for (Branch_Place_of_Supply__mdt cmt : listCmt) {
            if (!String.isBlank(cmt.CompanyName__c) && !String.isBlank(cmt.SalesManagerUserId__c)) {
                mapCompanyToUserId.put(cmt.CompanyName__c.toLowerCase(), (Id)cmt.SalesManagerUserId__c);
            } else if (!String.isBlank(cmt.City__c) && !String.isBlank(cmt.SalesManagerUserId__c)) {
                mapCityToUserId.put(cmt.City__c, (Id)cmt.SalesManagerUserId__c);
            }
        }
 
        // Step 4: Company substring → city → Central queue
        Id idCentralQueue = getCentralQueueId();
 
        for (Lead ld : listCandidates) {
            Boolean isMatched = false;
 
            if (!String.isBlank(ld.Company) && !mapCompanyToUserId.isEmpty()) {
                String strCompanyLower = ld.Company.toLowerCase();
                for (String companyKey : mapCompanyToUserId.keySet()) {
                    if (!String.isBlank(companyKey) && strCompanyLower.contains(companyKey)) {
                        ld.OwnerId = mapCompanyToUserId.get(companyKey);
                        isMatched = true;
                        break;
                    }
                }
            }
 
            if (!isMatched && !String.isBlank(ld.Place_of_Supply__c)) {
                Id idUser = mapCityToUserId.get(ld.Place_of_Supply__c);
                if (idUser != null) {
                    ld.OwnerId = idUser;
                    isMatched = true;
                }
            }
 
            if (!isMatched && idCentralQueue != null) {
                ld.OwnerId = idCentralQueue;
            }
 
            if (isBeforeUpdate) {
                ld.Already_Owner_Assigned__c = true;
            }
        }
    }
 
    public static void trackRerouted(List<Lead> listLeads) {
        if (listLeads == null) return;
        for (Lead ld : listLeads) {
            if (ld.LeadSource == 'Website' && !String.isBlank(ld.Place_of_Supply__c)) {
                reroutedThisTxn.add(ld.Id);
            }
        }
    }
 
    public static void markOwnersAssigned(List<Lead> listLeads) {
        if (listLeads == null || listLeads.isEmpty()) return;
 
        List<Lead> listToUpdate = new List<Lead>();
        for (Lead ld : listLeads) {
            if (ld.Already_Owner_Assigned__c == false) {
                listToUpdate.add(new Lead(
                    Id = ld.Id,
                    Already_Owner_Assigned__c = true
                ));
            }
        }
        if (!listToUpdate.isEmpty()) {
            update listToUpdate;
        }
    }
}