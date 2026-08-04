public with sharing class StageLeadPreparationService {

    private static final Set<String> STAGE_PREP_STATUSES = new Set<String>{
        'On Hold',
        'Disqualified',
        'Closed - Not Converted'
    };

    public class PreparedRecordResult {
        @AuraEnabled public Id accountId;
        @AuraEnabled public String accountName;
        @AuraEnabled public Boolean accountWasExisting;
        @AuraEnabled public Id contactId;
        @AuraEnabled public String contactName;
        @AuraEnabled public Boolean contactWasExisting;
    }

    @AuraEnabled
    public static PreparedRecordResult createAccountAndContact(Id leadId) {
        try {
            if (leadId == null) {
                throw new AuraHandledException('Lead Id is required');
            }

            Lead leadRecord = [
                SELECT Id, Status, GST_No__c, UnRegistered_Business__c, Company,
                       Industry, Place_of_Supply__c, Customer_Type__c,
                       OwnerId, IsConverted, Conversion_Approval_Status__c,
                       FirstName, LastName, Salutation,
                       Email, MobilePhone, Phone,
                       Department__c, New_Department__c
                FROM Lead
                WHERE Id = :leadId
                LIMIT 1
            ];

            if (leadRecord.IsConverted) {
                throw new AuraHandledException('Lead is already converted.');
            }
            if (!STAGE_PREP_STATUSES.contains(leadRecord.Status)) {
                throw new AuraHandledException(
                    'Account and Contact preparation is only allowed for On Hold, '
                    + 'Disqualified, or Closed - Not Converted leads.'
                );
            }

            Id existingMatchedAccountId = findExistingAccountIdByGst(leadRecord.GST_No__c);
            Boolean requiresApproval = existingMatchedAccountId == null;
            if (requiresApproval && !isApprovalApproved(leadRecord.Conversion_Approval_Status__c)) {
                throw new AuraHandledException(
                    'Lead approval is required before preparing Account and Contact.'
                );
            }

            Id ownerId = resolveAccountOwnerId(leadRecord.OwnerId);

            AccountCreationService.AccountCreationInput accountInput = new AccountCreationService.AccountCreationInput();
            accountInput.companyName = leadRecord.Company;
            accountInput.placeOfSupply = leadRecord.Place_of_Supply__c;
            accountInput.gstNumber = leadRecord.GST_No__c;
            accountInput.industry = leadRecord.Industry;
            accountInput.accountType = leadRecord.Customer_Type__c;
            accountInput.isUnregistered = leadRecord.UnRegistered_Business__c;
            accountInput.ownerId = ownerId;
            accountInput.sourceRecordId = leadId;

            List<AccountCreationService.AccountCreationOutput> accountOutputs =
                AccountCreationService.createOrMatch(
                    new List<AccountCreationService.AccountCreationInput>{ accountInput }
                );
            if (accountOutputs.isEmpty() || accountOutputs[0] == null || accountOutputs[0].accountId == null) {
                throw new AuraHandledException('Account creation/match failed');
            }

            ContactCreationService.ContactCreationInput contactInput = new ContactCreationService.ContactCreationInput();
            contactInput.accountId = accountOutputs[0].accountId;
            contactInput.salutation = leadRecord.Salutation;
            contactInput.firstName = leadRecord.FirstName;
            contactInput.lastName = leadRecord.LastName;
            contactInput.email = leadRecord.Email;
            contactInput.mobilePhone = leadRecord.MobilePhone;
            contactInput.phone = leadRecord.Phone;
            contactInput.department = String.isNotBlank(leadRecord.New_Department__c)
                ? leadRecord.New_Department__c
                : leadRecord.Department__c;

            ContactCreationService.ContactCreationOutput contactOutput =
                ContactCreationService.createOrMatchSingle(contactInput);

            Account accountRecord = [
                SELECT Id, Name
                FROM Account
                WHERE Id = :accountOutputs[0].accountId
                LIMIT 1
            ];

            PreparedRecordResult result = new PreparedRecordResult();
            result.accountId = accountRecord.Id;
            result.accountName = accountRecord.Name;
            result.accountWasExisting = accountOutputs[0].wasExisting == true;
            result.contactId = contactOutput.contactId;
            result.contactName = contactOutput.contactName;
            result.contactWasExisting = contactOutput.wasExisting == true;
            return result;
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException('Failed to prepare Account and Contact: ' + e.getMessage());
        }
    }

    private static Boolean isApprovalApproved(String approvalStatus) {
        return approvalStatus == 'Approved';
    }

    private static Id findExistingAccountIdByGst(String gstNumber) {
        String normalizedGst = String.isBlank(gstNumber) ? null : gstNumber.trim();
        if (String.isBlank(normalizedGst) || normalizedGst.length() != 15) {
            return null;
        }

        List<Account> listAcc = [
            SELECT Id
            FROM Account
            WHERE Billing_GST__c = :normalizedGst
            LIMIT 1
        ];
        return listAcc.isEmpty() ? null : listAcc[0].Id;
    }

    private static Id resolveAccountOwnerId(Id leadOwnerId) {
        Id resolvedOwnerId = null;
        if (leadOwnerId != null && String.valueOf(leadOwnerId).startsWith('005')) {
            List<User> listOwner = [SELECT Id, ManagerId FROM User WHERE Id = :leadOwnerId LIMIT 1];
            if (!listOwner.isEmpty() && listOwner[0].ManagerId != null) {
                resolvedOwnerId = listOwner[0].ManagerId;
            } else {
                resolvedOwnerId = leadOwnerId;
            }
        } else {
            resolvedOwnerId = UserInfo.getUserId();
        }

        if (resolvedOwnerId == null || !String.valueOf(resolvedOwnerId).startsWith('005')) {
            resolvedOwnerId = UserInfo.getUserId();
        }
        return resolvedOwnerId;
    }
}