public with sharing class LeadPrefillController {

    /**
     * Returns a map of Lead field API name -> value, derived from the selected
     * Account and/or Contact. Either id may be null. Used by leadRecordForm LWC
     * to prepopulate the New Lead form after the Account/Contact selection step.
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getPrefill(Id accountId, Id contactId) {
        Map<String, Object> values = new Map<String, Object>();

        if (accountId != null) {
            List<Account> accs = [
                SELECT Name, Phone, Website, Industry, Sub_Industry__c,
                       Place_of_Supply__c, Billing_GST__c, UnRegistered_Business__c,
                       Purchase_Plan__c, Region__c, Referred_By__c, Existing_Customer__c,
                       BillingStreet, BillingCity, BillingState, BillingStateCode,
                       BillingPostalCode, BillingCountry, BillingCountryCode,Account_Type__c
                FROM Account WHERE Id = :accountId LIMIT 1
            ];
            if (!accs.isEmpty()) {
                Account a = accs[0];
                putIfPresent(values, 'Company', a.Name);
                putIfPresent(values, 'Phone', a.Phone);
                putIfPresent(values, 'Website', a.Website);
                putIfPresent(values, 'Industry', a.Industry);
                putIfPresent(values, 'Sub_Industry__c', a.Sub_Industry__c);
                putIfPresent(values, 'Place_of_Supply__c', a.Place_of_Supply__c);
                putIfPresent(values, 'GST_No__c', a.Billing_GST__c);
                if (a.UnRegistered_Business__c != null) {
                    values.put('UnRegistered_Business__c', a.UnRegistered_Business__c);
                }
                putIfPresent(values, 'Purchase_Plan__c', a.Purchase_Plan__c);
                putIfPresent(values, 'Region__c', a.Region__c);
                putIfPresent(values, 'Referred_By__c', a.Referred_By__c);
                if (a.Existing_Customer__c != null) {
                    values.put('Existing_Customer__c', a.Existing_Customer__c);
                }
                putIfPresent(values, 'Customer_Type__c', a.Account_Type__c);
                putIfPresent(values, 'Street', a.BillingStreet);
                putIfPresent(values, 'City', a.BillingCity);
                putIfPresent(values, 'StateCode', a.BillingStateCode);
                putIfPresent(values, 'State', a.BillingState);
                putIfPresent(values, 'PostalCode', a.BillingPostalCode);
                putIfPresent(values, 'CountryCode', a.BillingCountryCode);
                putIfPresent(values, 'Country', a.BillingCountry);
            }
        }

        if (contactId != null) {
            List<Contact> cons = [
                SELECT Salutation, FirstName, LastName, Email, Phone, MobilePhone,
                       Title, Department, Department__c, Designation__c
                FROM Contact WHERE Id = :contactId LIMIT 1
            ];
            if (!cons.isEmpty()) {
                Contact c = cons[0];
                putIfPresent(values, 'Salutation', c.Salutation);
                putIfPresent(values, 'FirstName', c.FirstName);
                putIfPresent(values, 'LastName', c.LastName);
                putIfPresent(values, 'Email', c.Email);
                // Contact phone/mobile take precedence over the account phone.
                putIfPresent(values, 'Phone', c.Phone);
                putIfPresent(values, 'MobilePhone', c.MobilePhone);
                putIfPresent(values, 'Title', c.Title);
                putIfPresent(values, 'Job_Title__c',
                    String.isNotBlank(c.Designation__c) ? c.Designation__c : c.Title);
                putIfPresent(values, 'Department__c',
                    String.isNotBlank(c.Department__c) ? c.Department__c : c.Department);
            }
        }

        return values;
    }

    /**
     * Returns contacts directly related to the given Account so the New Lead
     * selection screen can show them as a dropdown immediately on click.
     */
    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> getRelatedContacts(Id accountId) {
        List<Map<String, Object>> results = new List<Map<String, Object>>();
        if (accountId == null) return results;

        for (Contact c : [
            SELECT Id, Name, Email, Title
            FROM Contact
            WHERE AccountId = :accountId
            ORDER BY Name ASC
            LIMIT 200
        ]) {
            Map<String, Object> row = new Map<String, Object>();
            row.put('value', c.Id);
            row.put('label', c.Name);
            String sub = '';
            if (String.isNotBlank(c.Email)) sub = c.Email;
            if (String.isNotBlank(c.Title)) {
                sub = String.isBlank(sub) ? c.Title : sub + ' • ' + c.Title;
            }
            row.put('description', sub);
            results.add(row);
        }
        return results;
    }

    private static void putIfPresent(Map<String, Object> values, String key, String val) {
        if (String.isNotBlank(val)) {
            values.put(key, val);
        }
    }
}