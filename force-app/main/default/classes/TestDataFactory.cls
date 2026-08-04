@isTest
public with sharing class TestDataFactory {
    public static Account createAccountWithGst(String strGst) {
        String safeGst = String.isBlank(strGst) ? null : strGst.left(15);
        Account acc = new Account(
            Name = 'TDF Acc ' + String.valueOf(Datetime.now().getTime()),
            Billing_GST__c = safeGst
        );
        insert acc;
        return acc;
    }

    public static AccountCreationService.AccountCreationInput buildAccountCreationInput(
        String companyName,
        String placeOfSupply,
        String gstNumber,
        String industry,
        String accountType,
        Boolean isUnregistered,
        Id ownerId,
        Id sourceRecordId
    ) {
        AccountCreationService.AccountCreationInput inp = new AccountCreationService.AccountCreationInput();
        inp.companyName = companyName;
        inp.placeOfSupply = placeOfSupply;
        inp.gstNumber = gstNumber;
        inp.industry = industry;
        inp.accountType = accountType;
        inp.isUnregistered = isUnregistered;
        inp.ownerId = ownerId;
        inp.sourceRecordId = sourceRecordId;
        return inp;
    }

    public static Opportunity createOpportunity(String name, Id accountId, String stageName) {
        Opportunity opp = new Opportunity(
            Name = name,
            StageName = stageName,
            CloseDate = Date.today().addDays(30),
            AccountId = accountId,
            OwnerId = UserInfo.getUserId()
        );
        insert opp;
        return opp;
    }

    public static Quote createQuote(String name, String currencyCode, Decimal exchangeRate, Id opportunityId) {
        Quote q = new Quote(
            Name = name,
            Status = 'Presented',
            CurrencyIsoCode = currencyCode,
            Exchange_Rate__c = exchangeRate,
            Revision_Number__c = 'REV-001',
            OpportunityId = opportunityId,
            OwnerId = UserInfo.getUserId()
        );
        insert q;
        return q;
    }

    public static List<Quote> createQuotes(List<Map<String, Object>> quoteSpecs, Id opportunityId) {
        List<Quote> quotes = new List<Quote>();
        for (Map<String, Object> spec : quoteSpecs) {
            Quote q = new Quote(
                Name = (String) spec.get('name'),
                Status = 'Presented',
                CurrencyIsoCode = (String) spec.get('currency'),
                Exchange_Rate__c = (Decimal) spec.get('rate'),
                Revision_Number__c = 'REV-001',
                OpportunityId = opportunityId,
                OwnerId = UserInfo.getUserId()
            );
            quotes.add(q);
        }
        if (!quotes.isEmpty()) {
            insert quotes;
        }
        return quotes;
    }

    public static Lead createLeadForConversion(String uniqueSuffix) {
        Lead ld = new Lead(
            FirstName = 'Test',
            LastName = 'Lead ' + uniqueSuffix,
            Company = 'TestCompany ' + uniqueSuffix,
            Job_Title__c = 'Manager',
            Email = 'lead+' + uniqueSuffix + '@example.com',
            MobilePhone = '9876543210',
            STD_Code__c = '120',
            Phone = '98765432',
            Status = 'Nurture / In Progress',
            LeadSource = 'Phone',
            Industry = 'Industry',
            Customer_Type__c = 'Government',
            Rating = 'Hot',
            Purchase_Plan__c = 'Future (3-6 months)',
            Created_Via_Lead_Conversion__c = true,
            GST_No__c = '07TEST' + uniqueSuffix.left(8) + 'A'
        );
        insert ld;
        return ld;
    }

    public static Task buildFollowupTask() {
        return new Task(
            Subject = 'Follow up',
            Status = 'Not Started',
            Priority = 'Normal'
        );
    }
}