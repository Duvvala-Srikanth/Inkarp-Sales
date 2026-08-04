/**
* LeadConvertController (KAN-149)
* - Provides lead conversion state, conversion, and approval interactions
* - Runs in SYSTEM MODE (without sharing) — all SOQL and DML bypass FLS/sharing checks.
*/
public without sharing class LeadConvertController {

private static final Set<String> STAGE_PREP_STATUSES = new Set<String>{
    'On Hold',
    'Disqualified',
    'Closed - Not Converted'
};

public class LeadState {
    @AuraEnabled public Id      existingAccountId;
    @AuraEnabled public String  existingAccountName;
    @AuraEnabled public Id      existingContactId;
    @AuraEnabled public String  existingContactName;
    @AuraEnabled public String  leadStatus;
    @AuraEnabled public Boolean isStagePreparationStatus;
    @AuraEnabled public Boolean isUnregistered;
    @AuraEnabled public Boolean hasGST;
    @AuraEnabled public String  approvalStatus;
    @AuraEnabled public String  submittedOn;
    @AuraEnabled public String  pendingApprover;
    @AuraEnabled public Boolean isConverted;
    @AuraEnabled public Id      convertedAccountId;
    @AuraEnabled public String  convertedAccountName;
    @AuraEnabled public Id      convertedOpportunityId;
    @AuraEnabled public String  convertedOpportunityName;
    @AuraEnabled public Id      preparedContactId;
    @AuraEnabled public String  preparedContactName;
    @AuraEnabled public Boolean hasNewContactDetails;
    @AuraEnabled public Boolean requiresGstContactApproval;
}

@AuraEnabled
public static LeadState getLeadState(Id leadId) {
    if (leadId == null) {
        return new LeadState();
    }
    LeadState res = new LeadState();

        List<Lead> listLeads = [
                                SELECT Id, Status, Company, GST_No__c, UnRegistered_Business__c,
                                    Conversion_Approval_Status__c, IsConverted,
                                    ConvertedAccountId, ConvertedAccount.Name,
                                    ConvertedOpportunityId, ConvertedOpportunity.Name,
                Email, MobilePhone
        FROM Lead
        WHERE Id = :leadId
        LIMIT 1
    ];
    if (listLeads.isEmpty()) {
        return res;
    }
    Lead ld = listLeads[0];

    res.leadStatus            = ld.Status;
    res.isStagePreparationStatus = isStagePreparationStatus(ld.Status);
    res.approvalStatus       = ld.Conversion_Approval_Status__c;
    res.isUnregistered       = ld.UnRegistered_Business__c;
    res.hasGST               = String.isNotBlank(ld.GST_No__c);
    res.isConverted          = ld.IsConverted;
    res.convertedAccountId   = ld.ConvertedAccountId;
    res.convertedAccountName = (ld.IsConverted && ld.ConvertedAccountId != null)
        ? ld.ConvertedAccount.Name : null;
    res.convertedOpportunityId = ld.ConvertedOpportunityId;
    res.convertedOpportunityName = (ld.IsConverted && ld.ConvertedOpportunityId != null)
        ? ld.ConvertedOpportunity.Name : null;

    // approvalStatus is taken directly from Conversion_Approval_Status__c (set at line 61),
    // which is specific to the GST/unregistered conversion approval. The previous
    // "latest ProcessInstance" override is intentionally removed: it pulled in unrelated
    // approval processes (e.g. the creation-time Lead approval), which made an unrelated
    // Approved instance masquerade as a GST approval and bypassed the GST approval path.
    // The GST approval process must stamp this field on Final Approval/Rejection.
    //
    // Display-only enrichment: when the GST approval is in progress, populate
    // submittedOn / pendingApprover from the GST process's ProcessInstance ONLY.
    // Scoped to DeveloperName so the creation-time Lead approval can never leak in,
    // and it never touches res.approvalStatus (status stays from the GST field).
    if (!ld.IsConverted && res.approvalStatus == 'Submitted') {
        List<ProcessInstance> listPi = [
            SELECT CreatedDate,
                    (SELECT Actor.Name
                    FROM StepsAndWorkitems
                    WHERE StepStatus = 'Pending'
                    LIMIT 1)
            FROM ProcessInstance
            WHERE TargetObjectId = :leadId
            AND ProcessDefinition.DeveloperName = 'Lead_Unregistered_Approval_New_GST'
            AND Status = 'Pending'
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (!listPi.isEmpty()) {
            res.submittedOn = String.valueOf(listPi[0].CreatedDate.date());
            if (!listPi[0].StepsAndWorkitems.isEmpty()) {
                res.pendingApprover = listPi[0].StepsAndWorkitems[0].Actor.Name;
            }
        }
    }

    // GST exact match should remain available even after approval so conversion can reuse
    // the matched Account/Contact instead of attempting a duplicate Account insert.
    if (!ld.IsConverted) {
        Account matchedAccount = findReusableAccount(ld);
        if (matchedAccount != null) {
            res.existingAccountId = matchedAccount.Id;
            res.existingAccountName = matchedAccount.Name;

            if (String.isNotBlank(ld.Email) && String.isNotBlank(ld.MobilePhone)) {
                List<Contact> listContacts = [
                    SELECT Id, Name
                    FROM Contact
                    WHERE AccountId = :matchedAccount.Id
                    AND Email = :ld.Email
                    AND MobilePhone = :ld.MobilePhone
                    LIMIT 1
                ];
                if (!listContacts.isEmpty()) {
                    res.existingContactId = listContacts[0].Id;
                    res.existingContactName = listContacts[0].Name;
                }
            }

            if (res.isStagePreparationStatus) {
                res.preparedContactId = res.existingContactId;
                res.preparedContactName = res.existingContactName;
            }
        }
    }

    // Check if Lead has new contact details (GST + new phone/email) with existing account
    if (!ld.IsConverted && res.hasGST && res.existingAccountId != null) {
        res.hasNewContactDetails = hasNewContactDetails(ld);
        // Requires approval only if: GST populated + new contact details + existing account
        res.requiresGstContactApproval = res.hasNewContactDetails;
    }

    return res;
}

/**
    * Check if Lead's phone or email is new (not found in any existing Contact)
    * New requirement:
    *  - Only if a single Contact record exists with BOTH Email AND MobilePhone matching
    *    should we treat the contact as existing (no approval).
    *  - If either Email or MobilePhone is missing or the pair is not found on the same Contact,
    *    treat as new (submit for approval).
    *
    * @param ld Lead record with Email and MobilePhone
    * @return true if at least one field is new (submit for approval), false if both fields match a single Contact
    */
private static Boolean hasNewContactDetails(Lead ld) {
    if (ld == null) {
        return false;
    }

    // If both email and phone are blank, consider it as not new (no approval)
    if (String.isBlank(ld.Email) && String.isBlank(ld.MobilePhone)) {
        return false;
    }

    try {
        // Only consider "existing" when both fields are present and match the same Contact record.
        if (String.isNotBlank(ld.Email) && String.isNotBlank(ld.MobilePhone)) {
            // Match Email in SOQL (unaffected by formatting), then compare phone
            // on NORMALIZED values so a stored number without +91 still matches the
            // lead's +91-prefixed number. Avoids a false "new contact" -> false approval.
            String leadPhone = normalizePhone(ld.MobilePhone);
            List<Contact> listContact = [
                SELECT Id, MobilePhone
                FROM Contact
                WHERE Email = :ld.Email
            ];
            for (Contact c : listContact) {
                if (leadPhone == normalizePhone(c.MobilePhone)) {
                    return false; // existing contact -> not new
                }
            }
            // No contact with this email + (normalized) phone -> new
            return true;
        }

        // If only one of the fields is provided (email OR phone) then by rule treat as new:
        // "if any field is new send for approval either phone or email" and
        // "if both phone and email is found in one record then dont submit for approval"
        // Since both are not present, we cannot find a Contact with both values -> treat as new.
        return true;
    } catch (Exception e) {
        System.debug(LoggingLevel.ERROR, 'Error checking contact details: ' + e.getMessage());
        // Conservative: if the check errors, do not block conversion unexpectedly.
        // But per requirement, safer to avoid silent bypass; here we choose to treat as new (submit)
        // only if desired. We'll return true to require approval on error to be safe.
        return true;
    }
}

/**
    * Normalize a phone number for comparison: digits only, then drop a leading
    * 91 country code (or 0 trunk prefix) so '+918927917223' and '8927917223' match.
    */
private static String normalizePhone(String raw) {
    if (String.isBlank(raw)) {
        return '';
    }
    String digits = raw.replaceAll('[^0-9]', '');
    if (digits.length() == 12 && digits.startsWith('91')) {
        digits = digits.substring(2);
    } else if (digits.length() == 11 && digits.startsWith('0')) {
        digits = digits.substring(1);
    }
    return digits;
}


@AuraEnabled
public static Id convertLead(Id leadId, Id existingAccountId) {
    try {
        if (leadId == null) {
            throw new AuraHandledException('Lead Id is required');
        }

        // FIX 1: Added Email and MobilePhone to SOQL for Contact matching rule lookup
        List<Lead> listLeads = [
                SELECT Id, GST_No__c, UnRegistered_Business__c, Company,
                    Conversion_Approval_Status__c,
                    Industry, Place_of_Supply__c, Customer_Type__c,
                    OwnerId, IsConverted,
                    Email, MobilePhone, Related_Vendors__c,
                    Department__c
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];
        if (listLeads.isEmpty()) {
            throw new AuraHandledException('Lead not found or not accessible');
        }
        Lead ld = listLeads[0];

        if (ld.IsConverted) {
            throw new AuraHandledException('Lead is already converted.');
        }

        // Check approval requirements
        Account reusableCheck = findReusableAccount(ld);

        // siva prasad code 21-01-2026 restrict convert start
        // Apply branch restriction only when GST matches an existing Account
           if (
              reusableCheck != null &&
            String.isNotBlank(ld.GST_No__c)
            ) {
              validateOwnerBranch(ld, reusableCheck);
            }
            //end
        Boolean hasExistingAccount = (reusableCheck != null);
        Boolean hasNewContactInfo = hasNewContactDetails(ld);
        // New condition: GST + new contact details + existing account = requires approval
        Boolean requiresGstContactApproval = (String.isNotBlank(ld.GST_No__c) && hasNewContactInfo && hasExistingAccount);
        
        Boolean requiresApproval = ld.UnRegistered_Business__c == true || String.isNotBlank(ld.GST_No__c);
        if (requiresApproval && ld.Conversion_Approval_Status__c != 'Approved') {
            // Existing GST/unregistered match means the account is already known — no approval needed
            // UNLESS it has GST + new contact details + existing account
            if (reusableCheck == null || requiresGstContactApproval) {
                throw new AuraHandledException('Lead requires approval before conversion.');
            }
        }

        Id idAccountToUse = existingAccountId;

        if (idAccountToUse == null) {
            Account reusableAccount = findReusableAccount(ld);
            if (reusableAccount != null) {
                idAccountToUse = reusableAccount.Id;
            }
        }

        if (idAccountToUse == null) {
            // Resolve a valid User owner for Account (Accounts cannot be owned by Queues/Groups)
            Id idResolvedOwner = null;
            if (ld.OwnerId != null && String.valueOf(ld.OwnerId).startsWith('005')) {
                List<User> listOwner = [SELECT Id, ManagerId FROM User WHERE Id = :ld.OwnerId LIMIT 1];
                if (!listOwner.isEmpty() && listOwner[0].ManagerId != null) {
                    idResolvedOwner = listOwner[0].ManagerId;
                } else {
                    idResolvedOwner = ld.OwnerId;
                }
            } else {
                idResolvedOwner = UserInfo.getUserId();
            }
            if (idResolvedOwner == null || !String.valueOf(idResolvedOwner).startsWith('005')) {
                idResolvedOwner = UserInfo.getUserId();
            }

            if (ld.UnRegistered_Business__c == true) {
                idAccountToUse = createAccountForUnregistered(ld, idResolvedOwner);
            } else {
                AccountCreationService.AccountCreationInput input = new AccountCreationService.AccountCreationInput();
                input.companyName    = ld.Company;
                input.placeOfSupply  = ld.Place_of_Supply__c;
                input.industry       = ld.Industry;
                input.accountType    = ld.Customer_Type__c;
                input.gstNumber      = ld.GST_No__c; 
                input.ownerId        = idResolvedOwner;
                input.sourceRecordId = leadId;

                List<AccountCreationService.AccountCreationOutput> listOut =
                    AccountCreationService.createOrMatch(
                        new List<AccountCreationService.AccountCreationInput>{ input }
                    );
                if (listOut.isEmpty() || listOut[0] == null || listOut[0].accountId == null) {
                    throw new AuraHandledException('Account creation/match failed');
                }
                idAccountToUse = listOut[0].accountId;
            }
        }

        // Resolve a valid converted status
        String strConvertedStatus = 'Converted';
        try {
            List<LeadStatus> listStatuses = [
                SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1
            ];
            if (!listStatuses.isEmpty() && String.isNotBlank(listStatuses[0].MasterLabel)) {
                strConvertedStatus = listStatuses[0].MasterLabel;
            }
        } catch (Exception ignore) { }

        // Stamp flag so VR knows this is a legitimate conversion
        try {
            update new Lead(Id = leadId, Created_Via_Lead_Conversion__c = true);
        } catch (Exception e) {
            throw new AuraHandledException('Failed to initiate conversion: ' + e.getMessage());
        }

        // FIX 3: Look up existing Contact matching the duplicate rule criteria
        // Rule: Account (exact) AND Email (exact) AND MobilePhone (exact)
        // Only attempt lookup when all three values are present
        Id idExistingContact = null;
        if (idAccountToUse != null
            && (String.isNotBlank(ld.Email) || String.isNotBlank(ld.MobilePhone))) {

            List<Contact> listContacts = [
                SELECT Id, OwnerId
                FROM Contact
                WHERE AccountId   = :idAccountToUse
                AND (Email = :ld.Email OR MobilePhone = :ld.MobilePhone)
                LIMIT 1
            ];
            if (!listContacts.isEmpty()) {
                idExistingContact = listContacts[0].Id;
            }
        }

        // Build canonical Opportunity name at creation time: FY-AccountName
        // (Opportunity_Number__c is an AutoNumber assigned on insert — not available before save,
        //  so the number cannot be included here without a post-creation update)
        Integer mo = Date.today().month();
        Integer yr = Date.today().year();
        String fy = mo > 3
            ? String.valueOf(yr).right(2)     + '-' + String.valueOf(yr + 1).right(2)
            : String.valueOf(yr - 1).right(2) + '-' + String.valueOf(yr).right(2);
        String strAccName = String.isNotBlank(ld.Company) ? ld.Company : '';
        if (idAccountToUse != null) {
            List<Account> listAccName = [SELECT Name, OwnerId FROM Account WHERE Id = :idAccountToUse LIMIT 1];
            if (!listAccName.isEmpty() && String.isNotBlank(listAccName[0].Name)) {
                strAccName = listAccName[0].Name;
            }
        }

        // Convert Lead
        Database.LeadConvert lc = new Database.LeadConvert();
        lc.setLeadId(leadId);
        lc.setAccountId(idAccountToUse);
        lc.setConvertedStatus(strConvertedStatus);
        lc.setDoNotCreateOpportunity(false);
        lc.setOpportunityName(fy + '-' + strAccName);

        // Pass existing Contact Id if found — prevents duplicate rule from firing
        if (idExistingContact != null) {
            lc.setContactId(idExistingContact);
        }
        Database.LeadConvertResult lcr = Database.convertLead(lc);
        if (!lcr.isSuccess()) {
            if (!lcr.getErrors().isEmpty()) {
                throw new AuraHandledException(lcr.getErrors()[0].getMessage());
            }
            throw new AuraHandledException('Lead conversion failed.');
        }

        if (lcr.getContactId() != null && String.isNotBlank(ld.Department__c)) {
            update new Contact(Id = lcr.getContactId(), Department = ld.Department__c);
        }

        // Append Opportunity_Number__c to the name now that AutoNumber is assigned,
        // then map Related Vendors from Lead to the newly created Opportunity
        Id idOpp = lcr.getOpportunityId();
        if (idOpp != null) {
            try {
                List<Opportunity> listOppCheck = [
                    SELECT Id, Opportunity_Number__c
                    FROM   Opportunity
                    WHERE  Id = :idOpp
                    LIMIT  1
                ];
                Opportunity opportunityUpdate = new Opportunity(Id = idOpp);
                if (!listOppCheck.isEmpty()
                        && String.isNotBlank(listOppCheck[0].Opportunity_Number__c)) {
                    opportunityUpdate.Name = fy + '-' + strAccName
                        + '-' + listOppCheck[0].Opportunity_Number__c;
                }
                if (Schema.SObjectType.Opportunity.fields.getMap().containsKey('Related_Vendors__c')) {
                    opportunityUpdate.put('Related_Vendors__c', ld.get('Related_Vendors__c'));
                }
                update opportunityUpdate;

                Boolean hasOppField = Schema.sObjectType.Related_Vendor__c.fields.getMap()
                    .containsKey('Opportunity__c');
                if (hasOppField) {
                    List<Related_Vendor__c> listToUpdate = [
                        SELECT Id, Lead__c, Opportunity__c
                        FROM Related_Vendor__c
                        WHERE Lead__c = :leadId
                        AND (Opportunity__c = NULL OR Opportunity__c != :idOpp)
                        LIMIT 2000
                    ];
                    if (!listToUpdate.isEmpty()) {
                        for (Related_Vendor__c rv : listToUpdate) {
                            rv.Opportunity__c = idOpp;
                        }
                        update listToUpdate;
                    }
                }
            } catch (Exception mapEx) {
                System.debug(LoggingLevel.WARN,
                    'Related Vendor mapping to Opportunity skipped: ' + mapEx.getMessage());
            }
        }

        return idAccountToUse;

    } catch (AuraHandledException ahe) {
        throw ahe;
    } catch (Exception e) {
        System.debug(LoggingLevel.ERROR,
            'LeadConvertController.convertLead error: ' + e.getMessage()
            + '\n' + e.getStackTraceString());
        throw new AuraHandledException('Conversion failed: ' + e.getMessage());
    }
}

@AuraEnabled
public static void submitForApproval(Id leadId) {
    try {
        if (leadId == null) {
            throw new AuraHandledException('Lead Id is required');
        }

        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(leadId);

        // Pin the GST/Unregistered conversion approval process explicitly by its
        // DeveloperName. Passing the ProcessDefinition Id is unreliable (the Id is
        // version-specific and the Approval API may not resolve it -> NO_APPLICABLE_PROCESS).
        // Without pinning, Approval.process() falls back to processOrder and the
        // creation-time 'Lead_Approval' (order 1) fires instead of the GST approval.
        req.setProcessDefinitionNameOrId('Lead_Unregistered_Approval_New_GST');

        req.setSkipEntryCriteria(true);

        Approval.ProcessResult pr = Approval.process(req);
        if (pr == null || !pr.isSuccess()) {
            throw new AuraHandledException('Approval submission failed.');
        }

        try {
            update new Lead(Id = leadId, Conversion_Approval_Status__c = 'Submitted');
        } catch (DmlException ignoreUpdate) { }

    } catch (AuraHandledException ahe) {
        throw ahe;
    } catch (Exception e) {
        String msg = e.getMessage();
        if (msg != null && msg.contains('NO_APPLICABLE_PROCESS')) {
            throw new AuraHandledException(
                'No applicable approval process found for Lead. '
                + 'Ensure an active Lead approval process exists or update the process name.'
            );
        }
        throw new AuraHandledException('Failed to submit for approval: ' + msg);
    }
}

@AuraEnabled
public static void resetApprovalStatus(Id leadId) {
    try {
        if (leadId == null) {
            throw new AuraHandledException('Lead Id is required');
        }
        update new Lead(Id = leadId, Conversion_Approval_Status__c = null);
    } catch (AuraHandledException ahe) {
        throw ahe;
    } catch (DmlException dmlEx) {
        throw new AuraHandledException('Failed to reset approval status: ' + dmlEx.getMessage());
    } catch (Exception e) {
        throw new AuraHandledException('Failed to reset approval status: ' + e.getMessage());
    }
}

/**
    * Create a minimal Account for Unregistered businesses without setting Billing_GST__c.
    */
private static Id createAccountForUnregistered(Lead ld, Id idOwner) {
    Account acc = new Account();
    acc.Name    = String.isNotBlank(ld.Company)
        ? ld.Company
        : 'Converted Account - ' + String.valueOf(ld.Id).right(6);
    acc.OwnerId = idOwner;
    acc.Created_Via_Lead_Conversion__c = true;
    acc.UnRegistered_Business__c       = true;
    acc.Billing_GST__c                 = System.Label.GST_Unregistered_Placeholder;
    insert acc;
    return acc.Id;
}

private static Boolean isStagePreparationStatus(String leadStatus) {
    return String.isNotBlank(leadStatus) && STAGE_PREP_STATUSES.contains(leadStatus);
}

private static Account findReusableAccount(Lead ld) {
    if (ld == null) {
        return null;
    }

    String strGstRaw = (ld.GST_No__c == null) ? null : ld.GST_No__c.trim();
    if (String.isNotBlank(strGstRaw) && strGstRaw.length() == 15) {
        List<Account> listAcc = [
            SELECT Id, Name, OwnerId
            FROM Account
            WHERE Billing_GST__c = :strGstRaw
            LIMIT 1
        ];
        if (!listAcc.isEmpty()) {
            return listAcc[0];
        }
    }

    if (ld.UnRegistered_Business__c == true && String.isNotBlank(ld.Company)) {
        String placeholderGst = System.Label.GST_Unregistered_Placeholder;
        List<Account> listAcc = [
            SELECT Id, Name, OwnerId
            FROM Account
            WHERE Name = :ld.Company
            AND Created_Via_Lead_Conversion__c = true
            AND (UnRegistered_Business__c = true OR Billing_GST__c = :placeholderGst)
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];
        if (!listAcc.isEmpty()) {
            return listAcc[0];
        }
    }

    return null;
}


// Siva Prasad code 21-07-2026 for Branch conversion restriction

private static void validateOwnerBranch(
Lead leadRecord,
Account matchedAccount
) {
if (leadRecord == null || matchedAccount == null) {
    return;
}

// Lead may be owned by a Queue.
if (leadRecord.OwnerId == null ||
    !String.valueOf(leadRecord.OwnerId).startsWith('005')) {

    throw new AuraHandledException(
        'Lead conversion is blocked because the Lead is not owned by a salesperson.'
    );
}

// Account must be owned by a User.
if (matchedAccount.OwnerId == null ||
    !String.valueOf(matchedAccount.OwnerId).startsWith('005')) {

    throw new AuraHandledException(
        'Lead conversion is blocked because the matched Account does not have a valid owner.'
    );
}

Set<Id> ownerIds = new Set<Id>{
    leadRecord.OwnerId,
    matchedAccount.OwnerId
};

Map<Id, User> ownersById = new Map<Id, User>([
    SELECT Id,
            Name,
            Branch__c, Title
    FROM User
    WHERE Id IN :ownerIds
]);

User leadOwner =
    ownersById.get(leadRecord.OwnerId);

User accountOwner =
    ownersById.get(matchedAccount.OwnerId);

    // 21-07-2026
    if (leadOwner == null || accountOwner == null) {
    throw new AuraHandledException(
        'Lead conversion is blocked because owner details could not be found.'
    );
    }
 
    // PM users are allowed to convert Leads for any branch.
    // i used equals for safer purpose you can use equalsIgnoreCase for no capitals
    String leadOwnerType = leadOwner.Title ;

    if (
    String.isNotBlank(leadOwner.Title ) &&
    leadOwner.Title.trim().equals('PM')
    ) {
    return;
    }

String leadBranch =
    leadOwner == null
        ? null
        : leadOwner.Branch__c;

String accountBranch =
    accountOwner == null
        ? null
        : accountOwner.Branch__c;

if (String.isBlank(leadBranch) ||
    String.isBlank(accountBranch)) {

    throw new AuraHandledException(
        'Lead conversion is blocked because the branch is not assigned to the Lead Owner or Account Owner.'
    );
}

if (!leadBranch.equalsIgnoreCase(accountBranch)) {
    throw new AuraHandledException(
        'Lead conversion is blocked. ' +
        'Lead Owner Branch: ' + leadBranch +
        '. Account Owner Branch: ' + accountBranch +
        '. Please transfer the Lead or Account to the correct salesperson before conversion.'
    );
}
}
}