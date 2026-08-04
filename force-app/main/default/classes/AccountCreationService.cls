/**
 * AccountCreationService: Invocable for Lead conversion path (KAN-149)
 * - Matches by GST (Billing_GST__c) or creates new Account
 * - Derives Branch_Name__c from Branch_Place_of_Supply__mdt (City__c -> BranchName__c)
 * - Stamps Created_Via_Lead_Conversion__c = true
 * - Stamps Billing_GST__c with:
 *      - 'Unregistered Business' when isUnregistered = true (placeholder for Custom Label GST_Lead_Unregistered)
 *      - trimmed gstNumber otherwise (or blank when none)
 *
 * NOTE: Replace UNREGISTERED_LABEL constant with Custom Label reference when label is added.
 */
public with sharing class AccountCreationService {

    // Placeholder for Label.GST_Lead_Unregistered (create label in a later step)
    private static final String UNREGISTERED_LABEL = System.Label.GST_Unregistered_Placeholder;

    public class AccountCreationInput {
        @InvocableVariable(required=true)  public String companyName;
        @InvocableVariable(required=true)  public String placeOfSupply;
        @InvocableVariable(required=false) public String gstNumber;
        @InvocableVariable(required=false) public String industry;
        @InvocableVariable(required=false) public String accountType;
        @InvocableVariable(required=false) public Boolean isUnregistered;
        @InvocableVariable(required=false) public Id ownerId;
        @InvocableVariable(required=false) public Id sourceRecordId;
    }

    public class AccountCreationOutput {
        @InvocableVariable public Id accountId;
        @InvocableVariable public Boolean wasExisting;
    }

    @InvocableMethod(label='Create or Match Account from Lead')
    public static List<AccountCreationOutput> createOrMatch(List<AccountCreationInput> listInputs) {
        List<AccountCreationOutput> listOutputs = new List<AccountCreationOutput>();
        if (listInputs == null || listInputs.isEmpty()) {
            return listOutputs;
        }
        for (AccountCreationInput inp : listInputs) {
            listOutputs.add(processSingle(inp));
        }
        return listOutputs;
    }

    private static AccountCreationOutput processSingle(AccountCreationInput inp) {
        AccountCreationOutput out = new AccountCreationOutput();

        // STEP 1 — GST exact match check
        String strGstLookup = (inp != null && String.isNotBlank(inp.gstNumber)) ? inp.gstNumber.trim() : null;
        if (String.isNotBlank(strGstLookup)) {
            List<Account> listExisting = [
                SELECT Id
                FROM Account
                WHERE Billing_GST__c = :strGstLookup
                WITH USER_MODE
                LIMIT 1
            ];
            if (!listExisting.isEmpty()) {
                out.accountId = listExisting[0].Id;
                out.wasExisting = true;
                return out;
            }
        }

        // STEP 2 — Derive Branch Name from CMT (optional)
        String strBranchName = '';
        if (inp != null && String.isNotBlank(inp.placeOfSupply)) {
            List<Branch_Place_of_Supply__mdt> listCmt = [
                SELECT BranchName__c
                FROM Branch_Place_of_Supply__mdt
                WHERE City__c = :inp.placeOfSupply
                LIMIT 1
            ];
            if (!listCmt.isEmpty() && listCmt[0].BranchName__c != null) {
                strBranchName = listCmt[0].BranchName__c;
            }
        }

        // STEP 3 — Determine GST value to stamp
        String strGstToStamp = '';
        if (inp != null && inp.isUnregistered == true) {
            strGstToStamp = UNREGISTERED_LABEL; // Replace with Label.GST_Lead_Unregistered when available
        } else if (String.isNotBlank(strGstLookup)) {
            strGstToStamp = strGstLookup;
        }

        // STEP 4 — Build new Account
        Account accNew = new Account(
            Name                           = (inp != null ? inp.companyName : null),
            Billing_GST__c                 = strGstToStamp,
            Industry                       = (inp != null ? inp.industry : null),
            Place_of_Supply__c             = (inp != null ? inp.placeOfSupply : null),
            Account_Type__c                = (inp != null ? inp.accountType : null),
            UnRegistered_Business__c       = (inp != null && inp.isUnregistered == true),
            Branch_Name__c                 = strBranchName,
            OwnerId                        = (inp != null && inp.ownerId != null) ? inp.ownerId : UserInfo.getUserId(),
            Created_Via_Lead_Conversion__c = true
        );

        insert accNew;

        out.accountId = accNew.Id;
        out.wasExisting = false;
        return out;
    }
}