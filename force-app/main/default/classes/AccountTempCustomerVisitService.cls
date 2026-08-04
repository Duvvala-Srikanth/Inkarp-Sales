public with sharing class AccountTempCustomerVisitService {
    private static final String STATUS_PENDING = 'Pending';

    public static List<Temp_Customer_Visit__c> createTempCustomerVisitsForNewAccounts(
        List<Account> listAccounts
    ) {
        List<Temp_Customer_Visit__c> listTempCustomerVisits = new List<Temp_Customer_Visit__c>();
        if (listAccounts == null || listAccounts.isEmpty()) {
            return listTempCustomerVisits;
        }

        for (Account accCurrent : listAccounts) {
            if (accCurrent == null || accCurrent.Id == null || String.isBlank(accCurrent.Name)) {
                continue;
            }

            listTempCustomerVisits.add(new Temp_Customer_Visit__c(
                Account_Name__c                = accCurrent.Name,
                AddressNew__Street__s          = accCurrent.BillingStreet,
                AddressNew__City__s            = accCurrent.BillingCity,
                AddressNew__StateCode__s       = accCurrent.BillingStateCode,
                AddressNew__PostalCode__s      = accCurrent.BillingPostalCode,
                AddressNew__CountryCode__s     = accCurrent.BillingCountryCode,
                Contact_Number__c              = accCurrent.Phone,
                Industry__c                    = accCurrent.Industry,
                Status__c                      = STATUS_PENDING,
                Sales_Manager__c               = accCurrent.OwnerId,
                Related_Account__c             = accCurrent.Id,
                Submitted_Date__c              = System.now()
            ));
        }

        if (!listTempCustomerVisits.isEmpty()) {
            insert listTempCustomerVisits;
        }

        return listTempCustomerVisits;
    }
}