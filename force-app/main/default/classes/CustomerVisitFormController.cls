/**
 * CustomerVisitFormController
 * Handles NEW + EDIT for customerVisitForm LWC
 */
public with sharing class CustomerVisitFormController {

    // ─── 1. Account Search ────────────────────────────────────────────────────

    @AuraEnabled(cacheable=false)
    public static List<AccountWrapper> searchAccounts(String searchTerm) {
        if (String.isBlank(searchTerm) || searchTerm.trim().length() < 2) {
            return new List<AccountWrapper>();
        }
        String normalised = normaliseAscii(searchTerm.trim());
        List<AccountWrapper> results = new List<AccountWrapper>();

        List<String> words = normalised.split('\\s+');
        List<String> likeClauses = new List<String>();
        for (String w : words) {
            likeClauses.add('Name LIKE \'%' + String.escapeSingleQuotes(w) + '%\'');
        }
        String whereClause = '(' + String.join(likeClauses, ' OR ') + ') AND IsDeleted = false';

        for (Account a : Database.query(
            'SELECT Id, Name, BillingCity, BillingState, BillingStateCode, BillingPostalCode, ' +
            'BillingCountry, BillingCountryCode, Phone, Industry, Sub_Industry__c, BillingStreet, ' +
            'Billing_GST__c, UnRegistered_Business__c, Account_Type__c ' +
            'FROM Account WHERE ' + whereClause + ' WITH USER_MODE LIMIT 20'
        )) {
            results.add(new AccountWrapper(a));
        }
        return results;
    }

    // ─── 2. Contacts by Account ───────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<ContactWrapper> getContactsByAccount(Id accountId) {
        List<ContactWrapper> wrappers = new List<ContactWrapper>();
        for (Contact c : [
            SELECT Id, Name, Salutation, FirstName, LastName, Email, Phone, MobilePhone,
                   Designation__c, Department, AccountId, Account.Name
            FROM   Contact
            WHERE  AccountId = :accountId AND IsDeleted = false
            ORDER BY Name LIMIT 50
        ]) {
            wrappers.add(new ContactWrapper(c));
        }
        return wrappers;
    }

    // ─── 2b. Global Contact Search ───────────────────────────────────────────
    // Delegates to CustomerVisitSharingHelper (without sharing) so the
    // "Search all contacts" toggle returns org-wide results regardless of
    // the running user's sharing rules.

    @AuraEnabled(cacheable=true)
    public static List<ContactWrapper> searchAllContacts(String searchTerm) {
        return CustomerVisitSharingHelper.searchAllContacts(searchTerm);
    }

    // ─── 2c. Reparent Contact ─────────────────────────────────────────────────
    // Delegates to CustomerVisitSharingHelper (without sharing) because the
    // Sales user may not own the contact they picked from the global search.

    @AuraEnabled
    public static void reparentContact(Id contactId, Id newAccountId) {
        if (contactId == null || newAccountId == null) {
            throw new AuraHandledException('Contact and Account are required to reparent.');
        }
        CustomerVisitSharingHelper.reparentContact(contactId, newAccountId);
    }

    // ─── 3. Temp Contact (for TEMP account source) ────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<ContactWrapper> getTempContact(Id tempId) {
        List<ContactWrapper> res = new List<ContactWrapper>();
        Temp_Customer_Visit__c t = [
            SELECT Salutation__c, First_Name__c, Last_Name__c,
                   Contact_Number__c, Email__c, Designation__c, Department__c
            FROM   Temp_Customer_Visit__c
            WHERE  Id = :tempId LIMIT 1
        ];
        ContactWrapper cw = new ContactWrapper();
        cw.id         = tempId;
        cw.salutation = t.Salutation__c;
        cw.firstName  = t.First_Name__c;
        cw.lastName   = t.Last_Name__c;
        cw.name       = ((t.Salutation__c != null ? t.Salutation__c + ' ' : '')
                      +  (t.First_Name__c != null ? t.First_Name__c + ' ' : '')
                      +  (t.Last_Name__c  != null ? t.Last_Name__c        : '')).trim();
        cw.phone      = t.Contact_Number__c;
        cw.email      = t.Email__c;
        cw.title      = t.Designation__c;
        cw.department = t.Department__c;
        res.add(cw);
        return res;
    }

    // ─── 4. Address Picklist Options ──────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static AddressPicklistResult getAddressPicklistOptions() {
        AddressPicklistResult res = new AddressPicklistResult();
        res.countries       = new List<PicklistOption>();
        res.statesByCountry = new Map<String, List<PicklistOption>>();

        Map<String, Schema.SObjectField> fm = Schema.SObjectType.Account.fields.getMap();
        if (!fm.containsKey('billingcountrycode') || !fm.containsKey('billingstatecode')) return res;

        List<Schema.PicklistEntry> countryEntries = fm.get('billingcountrycode').getDescribe().getPicklistValues();
        List<Schema.PicklistEntry> stateEntries   = fm.get('billingstatecode').getDescribe().getPicklistValues();

        List<String> countryCodeByIndex = new List<String>();
        for (Schema.PicklistEntry ce : countryEntries) {
            countryCodeByIndex.add(ce.getValue());
            if (ce.isActive()) {
                res.countries.add(new PicklistOption(ce.getLabel(), ce.getValue()));
                res.statesByCountry.put(ce.getValue(), new List<PicklistOption>());
            }
        }

        for (Schema.PicklistEntry se : stateEntries) {
            if (!se.isActive()) continue;
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(se));
            String validForB64 = (String) m.get('validFor');
            if (String.isBlank(validForB64)) continue;

            String hex = EncodingUtil.convertToHex(EncodingUtil.base64Decode(validForB64));
            PicklistOption opt = new PicklistOption(se.getLabel(), se.getValue());
            for (Integer i = 0; i < countryCodeByIndex.size(); i++) {
                Integer byteIdx = i / 8;
                Integer bitIdx  = 7 - Math.mod(i, 8);
                if ((byteIdx * 2) + 2 > hex.length()) break;
                Integer byteVal = base16ToInt(hex.substring(byteIdx * 2, byteIdx * 2 + 2));
                Integer mask = 1;
                for (Integer s = 0; s < bitIdx; s++) mask = mask * 2;
                if ((byteVal & mask) != 0) {
                    String countryCode = countryCodeByIndex[i];
                    if (res.statesByCountry.containsKey(countryCode)) {
                        res.statesByCountry.get(countryCode).add(opt);
                    }
                }
            }
        }
        return res;
    }

    private static Integer base16ToInt(String hex) {
        String digits = '0123456789ABCDEF';
        Integer result = 0;
        String upper = hex.toUpperCase();
        for (Integer i = 0; i < upper.length(); i++) {
            result = (result * 16) + digits.indexOf(upper.substring(i, i + 1));
        }
        return result;
    }

    public class AddressPicklistResult {
        @AuraEnabled public List<PicklistOption>              countries;
        @AuraEnabled public Map<String, List<PicklistOption>> statesByCountry;
    }

    public class PicklistOption {
        @AuraEnabled public String label;
        @AuraEnabled public String value;
        public PicklistOption(String l, String v) { this.label = l; this.value = v; }
    }

    // ─── 5. Get Visit Record (edit path) ──────────────────────────────────────

    @AuraEnabled
    public static Customer_Visit__c getVisitRecord(Id recordId) {
        try {
            return [
                SELECT  Id,
                        Account__c, Account__r.Name,
                        Account__r.BillingStreet, Account__r.BillingCity,
                        Account__r.BillingState, Account__r.BillingStateCode,
                        Account__r.BillingPostalCode, Account__r.BillingCountry,
                        Account__r.BillingCountryCode, Account__r.Billing_GST__c,
                        Account__r.UnRegistered_Business__c, Account__r.Account_Type__c,
                        Contact__c, Contact__r.Name,
                        Contact__r.Salutation, Contact__r.FirstName,
                        Contact__r.LastName, Contact__r.Department,
                        Company_Name__c, Contact_Person__c, Designation__c,
                        Phone__c, Email__c, Industry__c, Sub_Industry__c,
                        Follow_Up_Date__c, Demo__c, Visit_Notes__c,
                        GST_Number__c, Unregistered__c, Type_of_Customer__c
                FROM    Customer_Visit__c
                WHERE   Id = :recordId
                LIMIT   1
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching record: ' + e.getMessage());
        }
    }

    // ─── 6. Save Customer Visit (existing account path) ───────────────────────

    @AuraEnabled
    public static Id saveCustomerVisit(Map<String, Object> visitData) {
        try {
            Id safeAccId              = safeAccountId(visitData.get('accountId'));
            Id safeConId              = safeContactId(visitData.get('contactId'));
            Customer_Visit__c cv      = new Customer_Visit__c();
            cv.Account__c             = safeAccId;
            cv.Contact__c             = safeConId;
            cv.Matched_Account__c     = safeAccId;
            cv.Matched_Contact__c     = safeConId;
            cv.Company_Name__c        = (String)  visitData.get('companyName');
            cv.Contact_Person__c      = (String)  visitData.get('contactName');
            cv.Designation__c         = (String)  visitData.get('designation');
            cv.Phone__c               = (String)  visitData.get('phone');
            cv.Email__c               = (String)  visitData.get('email');
            cv.Industry__c            = (String)  visitData.get('industry');
            cv.Sub_Industry__c        = (String)  visitData.get('subIndustry');
            cv.Follow_Up_Date__c      = parseDate((String) visitData.get('followUpDate'));
            cv.Demo__c                = (Boolean) visitData.get('demoVisit');
            cv.Visit_Notes__c         = (String)  visitData.get('visitNotes');
            cv.GST_Number__c          = (String)  visitData.get('gstNumber');
            cv.Unregistered__c        = (Boolean) visitData.get('unRegisteredGst');
            cv.Type_of_Customer__c    = (String)  visitData.get('typeOfCustomer');
            insert cv;
            return cv.Id;
        } catch (Exception e) {
            throw new AuraHandledException('Error saving visit: ' + e.getMessage());
        }
    }

    // ─── 6b. Save CV + Temp atomically (new account path) ────────────────────

    @AuraEnabled
    public static Id saveVisitWithNewAccount(
            Map<String, Object> visitData,
            Map<String, Object> newAccData) {
        try {
            Customer_Visit__c cv   = new Customer_Visit__c();
            cv.Company_Name__c     = (String)  visitData.get('companyName');
            cv.Contact_Person__c   = (String)  visitData.get('contactName');
            cv.Designation__c      = (String)  visitData.get('designation');
            cv.Phone__c            = (String)  visitData.get('phone');
            cv.Email__c            = (String)  visitData.get('email');
            cv.Industry__c         = (String)  visitData.get('industry');
            cv.Sub_Industry__c     = (String)  visitData.get('subIndustry');
            cv.Follow_Up_Date__c   = parseDate((String) visitData.get('followUpDate'));
            cv.Demo__c             = (Boolean) visitData.get('demoVisit');
            cv.Visit_Notes__c      = (String)  visitData.get('visitNotes');
            cv.GST_Number__c       = (String)  visitData.get('gstNumber');
            cv.Unregistered__c     = (Boolean) visitData.get('unRegisteredGst');
            cv.Type_of_Customer__c = (String)  visitData.get('typeOfCustomer');
            insert cv;

            Temp_Customer_Visit__c tmp     = new Temp_Customer_Visit__c();
            tmp.Customer_Visit__c          = cv.Id;
            tmp.Account_Name__c            = (String)  newAccData.get('accountName');
            tmp.AddressNew__Street__s      = (String)  newAccData.get('street');
            tmp.AddressNew__City__s        = (String)  newAccData.get('city');
            tmp.AddressNew__StateCode__s   = (String)  newAccData.get('stateCode');
            tmp.AddressNew__PostalCode__s  = (String)  newAccData.get('postalCode');
            tmp.AddressNew__CountryCode__s = (String)  newAccData.get('countryCode');
            tmp.Salutation__c              = (String)  newAccData.get('salutation');
            tmp.First_Name__c              = (String)  newAccData.get('firstName');
            tmp.Last_Name__c               = (String)  newAccData.get('lastName');
            tmp.Contact_Number__c          = (String)  newAccData.get('contactNumber');
            tmp.Email__c                   = (String)  newAccData.get('email');
            tmp.Designation__c             = (String)  newAccData.get('designation');
            tmp.Department__c              = (String)  newAccData.get('department');
            tmp.Industry__c                = (String)  newAccData.get('industry');
            tmp.Sub_Industry__c            = (String)  newAccData.get('subIndustry');
            tmp.GST_Number__c              = (String)  newAccData.get('gstNumber');
            tmp.Unregistered__c            = (Boolean) newAccData.get('unRegisteredGst');
            tmp.Type_of_Customer__c        = (String)  newAccData.get('typeOfCustomer');
            tmp.Matched_Account__c         = safeAccountId(newAccData.get('matchedAccountId'));
            tmp.Matched_Contact__c         = safeContactId(newAccData.get('matchedContactId'));
            tmp.Status__c                  = 'Pending';
            tmp.Submitted_Date__c          = DateTime.now();
            String mgr                     = (String) newAccData.get('salesManagerId');
            tmp.Sales_Manager__c           = String.isNotBlank(mgr) ? (Id) mgr : UserInfo.getUserId();
            insert tmp;

            return cv.Id;
        } catch (Exception e) {
            throw new AuraHandledException('Error saving visit: ' + e.getMessage());
        }
    }

    // ─── 6c. Save CV + Temp (existing account, new contact path) ─────────────

    @AuraEnabled
    public static Id saveVisitWithNewContact(
            Map<String, Object> visitData,
            Map<String, Object> contactData) {
        try {
            Id accountId               = safeAccountId(visitData.get('accountId'));
            Customer_Visit__c cv       = new Customer_Visit__c();
            cv.Account__c              = accountId;
            cv.Matched_Account__c      = accountId;
            cv.Company_Name__c         = (String)  visitData.get('companyName');
            cv.Contact_Person__c       = (String)  visitData.get('contactName');
            cv.Designation__c          = (String)  visitData.get('designation');
            cv.Phone__c                = (String)  visitData.get('phone');
            cv.Email__c                = (String)  visitData.get('email');
            cv.Industry__c             = (String)  visitData.get('industry');
            cv.Sub_Industry__c         = (String)  visitData.get('subIndustry');
            cv.Follow_Up_Date__c       = parseDate((String) visitData.get('followUpDate'));
            cv.Demo__c                 = (Boolean) visitData.get('demoVisit');
            cv.Visit_Notes__c          = (String)  visitData.get('visitNotes');
            cv.GST_Number__c           = (String)  visitData.get('gstNumber');
            cv.Unregistered__c         = (Boolean) visitData.get('unRegisteredGst');
            insert cv;

            Temp_Customer_Visit__c tmp     = new Temp_Customer_Visit__c();
            tmp.Customer_Visit__c          = cv.Id;
            tmp.Account_Name__c            = (String)  contactData.get('accountName');
            tmp.AddressNew__Street__s      = (String)  contactData.get('street');
            tmp.AddressNew__City__s        = (String)  contactData.get('city');
            tmp.AddressNew__StateCode__s   = (String)  contactData.get('stateCode');
            tmp.AddressNew__PostalCode__s  = (String)  contactData.get('postalCode');
            tmp.AddressNew__CountryCode__s = (String)  contactData.get('countryCode');
            tmp.Industry__c                = (String)  contactData.get('industry');
            tmp.Sub_Industry__c            = (String)  contactData.get('subIndustry');
            tmp.GST_Number__c              = (String)  contactData.get('gstNumber');
            tmp.Unregistered__c            = (Boolean) contactData.get('unRegisteredGst');
            tmp.Type_of_Customer__c        = (String)  contactData.get('typeOfCustomer');
            tmp.Salutation__c              = (String)  contactData.get('salutation');
            tmp.First_Name__c              = (String)  contactData.get('firstName');
            tmp.Last_Name__c               = (String)  contactData.get('lastName');
            tmp.Contact_Number__c          = (String)  contactData.get('contactNumber');
            tmp.Email__c                   = (String)  contactData.get('email');
            tmp.Designation__c             = (String)  contactData.get('designation');
            tmp.Department__c              = (String)  contactData.get('department');
            tmp.Matched_Account__c         = accountId;
            tmp.Matched_Contact__c         = null;
            tmp.Status__c                  = 'Pending';
            tmp.Submitted_Date__c          = DateTime.now();
            String mgr                     = (String) contactData.get('salesManagerId');
            tmp.Sales_Manager__c           = String.isNotBlank(mgr) ? (Id) mgr : UserInfo.getUserId();
            insert tmp;

            return cv.Id;
        } catch (Exception e) {
            throw new AuraHandledException('Error saving visit: ' + e.getMessage());
        }
    }

    // ─── 6d. Save CV + Temp (existing acc + existing contact + delta fields) ──

    @AuraEnabled
    public static Id saveVisitWithExistingDelta(
            Map<String, Object> visitData,
            Map<String, Object> deltaData) {
        try {
            Id accountId               = safeAccountId(visitData.get('accountId'));
            Id contactId               = safeContactId(visitData.get('contactId'));
            Customer_Visit__c cv       = new Customer_Visit__c();
            cv.Account__c              = accountId;
            cv.Contact__c              = contactId;
            cv.Matched_Account__c      = accountId;
            cv.Matched_Contact__c      = contactId;
            cv.Company_Name__c         = (String)  visitData.get('companyName');
            cv.Contact_Person__c       = (String)  visitData.get('contactName');
            cv.Designation__c          = (String)  visitData.get('designation');
            cv.Phone__c                = (String)  visitData.get('phone');
            cv.Email__c                = (String)  visitData.get('email');
            cv.Industry__c             = (String)  visitData.get('industry');
            cv.Sub_Industry__c         = (String)  visitData.get('subIndustry');
            cv.Follow_Up_Date__c       = parseDate((String) visitData.get('followUpDate'));
            cv.Demo__c                 = (Boolean) visitData.get('demoVisit');
            cv.Visit_Notes__c          = (String)  visitData.get('visitNotes');
            cv.GST_Number__c           = (String)  visitData.get('gstNumber');
            cv.Unregistered__c         = (Boolean) visitData.get('unRegisteredGst');
            cv.Type_of_Customer__c     = (String)  visitData.get('typeOfCustomer');
            insert cv;

            Temp_Customer_Visit__c tmp     = new Temp_Customer_Visit__c();
            tmp.Customer_Visit__c          = cv.Id;
            tmp.Account_Name__c            = (String)  deltaData.get('accountName');
            tmp.AddressNew__Street__s      = (String)  deltaData.get('street');
            tmp.AddressNew__City__s        = (String)  deltaData.get('city');
            tmp.AddressNew__StateCode__s   = (String)  deltaData.get('stateCode');
            tmp.AddressNew__PostalCode__s  = (String)  deltaData.get('postalCode');
            tmp.AddressNew__CountryCode__s = (String)  deltaData.get('countryCode');
            tmp.Industry__c                = (String)  deltaData.get('industry');
            tmp.Sub_Industry__c            = (String)  deltaData.get('subIndustry');
            tmp.Type_of_Customer__c        = (String)  deltaData.get('typeOfCustomer');
            tmp.GST_Number__c              = (String)  deltaData.get('gstNumber');
            tmp.Unregistered__c            = (Boolean) deltaData.get('unRegisteredGst');
            tmp.Salutation__c              = (String)  deltaData.get('salutation');
            tmp.First_Name__c              = (String)  deltaData.get('firstName');
            tmp.Last_Name__c               = (String)  deltaData.get('lastName');
            tmp.Contact_Number__c          = (String)  deltaData.get('contactNumber');
            tmp.Email__c                   = (String)  deltaData.get('email');
            tmp.Designation__c             = (String)  deltaData.get('designation');
            tmp.Department__c              = (String)  deltaData.get('department');
            tmp.Matched_Account__c         = accountId;
            tmp.Matched_Contact__c         = contactId;
            tmp.Status__c                  = 'Pending';
            tmp.Submitted_Date__c          = DateTime.now();
            String mgr                     = (String) deltaData.get('salesManagerId');
            tmp.Sales_Manager__c           = String.isNotBlank(mgr) ? (Id) mgr : UserInfo.getUserId();
            insert tmp;

            return cv.Id;
        } catch (Exception e) {
            throw new AuraHandledException('Error saving visit: ' + e.getMessage());
        }
    }

    // ─── 7. Update Customer Visit (edit path) ─────────────────────────────────

    @AuraEnabled
    public static void updateCustomerVisit(Map<String, Object> visitData) {
        try {
            Id safeAccId              = safeAccountId(visitData.get('accountId'));
            Id safeConId              = safeContactId(visitData.get('contactId'));
            Customer_Visit__c cv      = new Customer_Visit__c(Id = (Id) visitData.get('recordId'));
            cv.Account__c             = safeAccId;
            cv.Contact__c             = safeConId;
            cv.Matched_Account__c     = safeAccId;
            cv.Matched_Contact__c     = safeConId;
            cv.Company_Name__c        = (String)  visitData.get('companyName');
            cv.Contact_Person__c      = (String)  visitData.get('contactName');
            cv.Designation__c         = (String)  visitData.get('designation');
            cv.Phone__c               = (String)  visitData.get('phone');
            cv.Email__c               = (String)  visitData.get('email');
            cv.Industry__c            = (String)  visitData.get('industry');
            cv.Sub_Industry__c        = (String)  visitData.get('subIndustry');
            cv.Follow_Up_Date__c      = parseDate((String) visitData.get('followUpDate'));
            cv.Demo__c                = (Boolean) visitData.get('demoVisit');
            cv.Visit_Notes__c         = (String)  visitData.get('visitNotes');
            cv.GST_Number__c          = (String)  visitData.get('gstNumber');
            cv.Unregistered__c        = (Boolean) visitData.get('unRegisteredGst');
            cv.Type_of_Customer__c    = (String)  visitData.get('typeOfCustomer');
            update cv;
        } catch (Exception e) {
            throw new AuraHandledException('Error updating visit: ' + e.getMessage());
        }
    }

    // ─── 8. Create Temp Record (new account path) ─────────────────────────────

    @AuraEnabled
    public static Id createTempRecord(Map<String, Object> formData) {
        try {
            Temp_Customer_Visit__c tmp     = new Temp_Customer_Visit__c();
            tmp.Account_Name__c            = (String)  formData.get('accountName');
            tmp.AddressNew__Street__s      = (String)  formData.get('street');
            tmp.AddressNew__City__s        = (String)  formData.get('city');
            tmp.AddressNew__StateCode__s   = (String)  formData.get('stateCode');
            tmp.AddressNew__PostalCode__s  = (String)  formData.get('postalCode');
            tmp.AddressNew__CountryCode__s = (String)  formData.get('countryCode');
            tmp.Salutation__c              = (String)  formData.get('salutation');
            tmp.First_Name__c              = (String)  formData.get('firstName');
            tmp.Last_Name__c               = (String)  formData.get('lastName');
            tmp.Contact_Number__c          = (String)  formData.get('contactNumber');
            tmp.Email__c                   = (String)  formData.get('email');
            tmp.Designation__c             = (String)  formData.get('designation');
            tmp.Department__c              = (String)  formData.get('department');
            tmp.Industry__c                = (String)  formData.get('industry');
            tmp.Sub_Industry__c            = (String)  formData.get('subIndustry');
            tmp.GST_Number__c              = (String)  formData.get('gstNumber');
            tmp.Unregistered__c            = (Boolean) formData.get('unRegisteredGst');
            tmp.Type_of_Customer__c        = (String)  formData.get('typeOfCustomer');
            tmp.Matched_Account__c         = safeAccountId(formData.get('matchedAccountId'));
            tmp.Matched_Contact__c         = safeContactId(formData.get('matchedContactId'));
            tmp.Status__c                  = 'Pending';
            tmp.Submitted_Date__c          = DateTime.now();
            String mgr                     = (String) formData.get('salesManagerId');
            tmp.Sales_Manager__c           = String.isNotBlank(mgr) ? (Id) mgr : UserInfo.getUserId();
            insert tmp;
            return tmp.Id;
        } catch (Exception e) {
            throw new AuraHandledException('Error creating temp record: ' + e.getMessage());
        }
    }

    // ─── 9. Check Duplicate ───────────────────────────────────────────────────

    public class DuplicateResult {
        @AuraEnabled public String accountId;
        @AuraEnabled public String accountName;
        @AuraEnabled public String contactId;
        @AuraEnabled public String contactName;
    }

    @AuraEnabled(cacheable=false)
    public static DuplicateResult checkDuplicate(Map<String, Object> formData) {
        String accName   = (String) formData.get('accountName');
        String email     = (String) formData.get('email');
        String phone     = (String) formData.get('contactNumber');
        String gstNumber = (String) formData.get('gstNumber');

        DuplicateResult result = new DuplicateResult();

        List<Account> accList = [SELECT Id, Name FROM Account WHERE Name = :accName LIMIT 1];
        if (!accList.isEmpty()) {
            result.accountId   = accList[0].Id;
            result.accountName = accList[0].Name;
        }

        if (String.isNotBlank(gstNumber)) {
            List<Account> gstList = [SELECT Id, Name FROM Account WHERE Billing_GST__c = :gstNumber LIMIT 1];
            if (!gstList.isEmpty()) {
                result.accountId   = gstList[0].Id;
                result.accountName = gstList[0].Name;
            }
        }

        List<Contact> conList = [
            SELECT Id, Name, AccountId, Account.Name FROM Contact
            WHERE  (Email = :email OR MobilePhone = :phone)
            LIMIT  1
        ];
        if (!conList.isEmpty()) {
            result.contactId   = conList[0].Id;
            result.contactName = conList[0].Name;
            if (result.accountId == null && conList[0].AccountId != null) {
                result.accountId   = conList[0].AccountId;
                result.accountName = conList[0].Account.Name;
            }
        }

        return result;
    }

    // ─── 9b. Get Temp record linked to a Customer Visit (edit mode) ───────────

    @AuraEnabled
    public static Temp_Customer_Visit__c getTempForVisit(Id cvId) {
        List<Temp_Customer_Visit__c> temps = [
            SELECT Id, Account_Name__c,
                   AddressNew__c,
                   AddressNew__Street__s, AddressNew__City__s,
                   AddressNew__StateCode__s, AddressNew__PostalCode__s,
                   AddressNew__CountryCode__s,
                   Type_of_Customer__c,
                   Industry__c, Sub_Industry__c,
                   Salutation__c, First_Name__c, Last_Name__c,
                   Contact_Number__c, Email__c,
                   Designation__c, Department__c,
                   GST_Number__c, Unregistered__c,
                   Matched_Account__c, Matched_Contact__c
            FROM   Temp_Customer_Visit__c
            WHERE  Customer_Visit__c = :cvId
            LIMIT  1
        ];
        return temps.isEmpty() ? null : temps[0];
    }

    // ─── 10. Promote Approved Temp ────────────────────────────────────────────

    @AuraEnabled
    public static void promoteApprovedTemp(Id tempId) {
        Temp_Customer_Visit__c tmp = [
            SELECT Id, Account_Name__c,
                   AddressNew__Street__s, AddressNew__City__s,
                   AddressNew__StateCode__s, AddressNew__PostalCode__s,
                   AddressNew__CountryCode__s,
                   Salutation__c, First_Name__c, Last_Name__c,
                   Contact_Number__c, Email__c, Customer_Visit__c,
                   Designation__c, Department__c, Industry__c, Sub_Industry__c
            FROM   Temp_Customer_Visit__c WHERE Id = :tempId
        ];

        Account acc            = new Account();
        acc.Name               = tmp.Account_Name__c;
        acc.BillingStreet      = tmp.AddressNew__Street__s;
        acc.BillingCity        = tmp.AddressNew__City__s;
        acc.BillingStateCode   = tmp.AddressNew__StateCode__s;
        acc.BillingPostalCode  = tmp.AddressNew__PostalCode__s;
        acc.BillingCountryCode = tmp.AddressNew__CountryCode__s;
        acc.Phone              = tmp.Contact_Number__c;
        acc.Industry           = tmp.Industry__c;
        insert acc;

        Contact con    = new Contact();
        con.AccountId  = acc.Id;
        con.Salutation = tmp.Salutation__c;
        con.FirstName  = tmp.First_Name__c;
        con.LastName   = String.isNotBlank(tmp.Last_Name__c) ? tmp.Last_Name__c : tmp.First_Name__c;
        con.Email      = tmp.Email__c;
        con.Phone      = tmp.Contact_Number__c;
        con.Title      = tmp.Designation__c;
        con.Department = tmp.Department__c;
        insert con;

        tmp.Status__c          = 'Approved';
        tmp.Related_Account__c = acc.Id;
        tmp.Related_Contact__c = con.Id;
        update tmp;

        if (tmp.Customer_Visit__c != null) {
            String fullName = ((tmp.Salutation__c != null ? tmp.Salutation__c + ' ' : '')
                            +  (tmp.First_Name__c != null ? tmp.First_Name__c + ' ' : '')
                            +  (tmp.Last_Name__c  != null ? tmp.Last_Name__c        : '')).trim();
            update new Customer_Visit__c(
                Id                = tmp.Customer_Visit__c,
                Contact_Person__c = fullName,
                Contact__c        = con.Id
            );
        }
    }

    // ─── 11. Reject Temp ──────────────────────────────────────────────────────

    @AuraEnabled
    public static void rejectTempRecord(Id tempId, String comments) {
        Temp_Customer_Visit__c tmp = [
            SELECT Id, Account_Name__c, Status__c,
                   OwnerId, Sales_Manager__c, Rejection_Comments__c
            FROM   Temp_Customer_Visit__c WHERE Id = :tempId
        ];
        String finalComments = String.isNotBlank(comments) ? comments : 'No comments provided.';

        tmp.Status__c             = 'Rejected';
        tmp.Rejection_Comments__c = finalComments;
        update tmp;

        // Second DML: write comments again so they survive any post-update automation.
        update new Temp_Customer_Visit__c(Id = tempId, Rejection_Comments__c = finalComments);

        Set<Id> userIds = new Set<Id>();
        if (tmp.OwnerId          != null) userIds.add(tmp.OwnerId);
        if (tmp.Sales_Manager__c != null) userIds.add(tmp.Sales_Manager__c);
        if (userIds.isEmpty()) return;

        Map<Id, User> userMap = new Map<Id, User>([
            SELECT Id, Name, Email FROM User WHERE Id IN :userIds
        ]);
        User owner = userMap.get(tmp.OwnerId);
        User mgr   = userMap.get(tmp.Sales_Manager__c);
        if (owner == null) return;

        try {
            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(new List<String>{ owner.Email });
            if (mgr != null && mgr.Id != owner.Id) {
                mail.setCcAddresses(new List<String>{ mgr.Email });
            }
            mail.setSubject('Action Required: Customer Visit Request Rejected – ' + tmp.Account_Name__c);
            mail.setHtmlBody(
                '<p>Dear ' + owner.Name + ',</p>'
                + '<p>The new account request for <strong>' + tmp.Account_Name__c
                + '</strong> has been <span style="color:#c23934;"><strong>Rejected</strong></span>.</p>'
                + '<p><strong>Rejection Comments:</strong><br/>'
                + tmp.Rejection_Comments__c.replace('\n', '<br/>') + '</p>'
                + '<p>Please review the information and resubmit. '
                + 'The system will automatically re-trigger this request '
                + 'for approval every 24 hours until it is resolved.</p>'
                + '<p><strong>Record ID:</strong> ' + tmp.Id + '</p>'
                + '<p>Thank you.</p>'
            );
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
        } catch (Exception e) {
            System.debug('Rejection email failed: ' + e.getMessage());
        }
    }

    // ─── Helpers ──────────────────────────────────────────────────────────────

    private static Id safeAccountId(Object val) {
        if (val == null) return null;
        Id parsed = (Id) val;
        return parsed.getSObjectType() == Account.SObjectType ? parsed : null;
    }

    private static Id safeContactId(Object val) {
        if (val == null) return null;
        Id parsed = (Id) val;
        return parsed.getSObjectType() == Contact.SObjectType ? parsed : null;
    }

    private static Date parseDate(String val) {
        return String.isNotBlank(val) ? Date.valueOf(val) : null;
    }

    private static String normaliseAscii(String input) {
        return input.replaceAll('[^\\x00-\\x7F]', '').trim();
    }

    // ─── Wrappers ─────────────────────────────────────────────────────────────

    public class AccountWrapper {
        @AuraEnabled public Id      id;
        @AuraEnabled public String  name;
        @AuraEnabled public String  city;
        @AuraEnabled public String  state;
        @AuraEnabled public String  stateCode;
        @AuraEnabled public String  phone;
        @AuraEnabled public String  industry;
        @AuraEnabled public String  subIndustry;
        @AuraEnabled public String  address;
        @AuraEnabled public String  gstNumber;
        @AuraEnabled public Boolean unregistered;
        @AuraEnabled public String  accountType;
        @AuraEnabled public String  postalCode;
        @AuraEnabled public String  country;
        @AuraEnabled public String  countryCode;

        public AccountWrapper(Account a) {
            this.id           = a.Id;
            this.name         = a.Name;
            this.city         = a.BillingCity;
            this.state        = a.BillingState;
            this.stateCode    = a.BillingStateCode;
            this.phone        = a.Phone;
            this.industry     = a.Industry;
            this.subIndustry  = a.Sub_Industry__c;
            this.address      = a.BillingStreet;
            this.postalCode   = a.BillingPostalCode;
            this.country      = a.BillingCountry;
            this.countryCode  = a.BillingCountryCode;
            this.unregistered = a.UnRegistered_Business__c == true;
            this.accountType  = a.Account_Type__c;
            this.gstNumber    = (a.UnRegistered_Business__c == true) ? null : a.Billing_GST__c;
        }
    }

    public class ContactWrapper {
        @AuraEnabled public Id     id;
        @AuraEnabled public String name;
        @AuraEnabled public String salutation;
        @AuraEnabled public String firstName;
        @AuraEnabled public String lastName;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;
        @AuraEnabled public String title;
        @AuraEnabled public String department;
        @AuraEnabled public Id     accountId;
        @AuraEnabled public String accountName;

        public ContactWrapper() {}
        public ContactWrapper(Contact c) {
            this.id         = c.Id;
            this.name       = c.Name;
            this.salutation = c.Salutation;
            this.firstName  = c.FirstName;
            this.lastName   = c.LastName;
            this.email      = c.Email;
            this.phone      = String.isNotBlank(c.MobilePhone) ? c.MobilePhone : c.Phone;
            this.title      = c.Designation__c;
            this.department = c.Department;
            this.accountId  = c.AccountId;
        }
    }
}