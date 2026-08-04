/**
 * CustomerVisitSharingHelper
 * Runs WITHOUT sharing so that:
 *   1. searchAllContacts returns all org contacts (the "Search all contacts"
 *      toggle is intentionally global — not restricted to the user's sharing).
 *   2. reparentContact can update a Contact the Sales user does not own.
 *
 * Everything else in CustomerVisitFormController stays with sharing.
 */
public without sharing class CustomerVisitSharingHelper {

    public static List<CustomerVisitFormController.ContactWrapper> searchAllContacts(String searchTerm) {
        List<CustomerVisitFormController.ContactWrapper> wrappers = new List<CustomerVisitFormController.ContactWrapper>();
        if (String.isBlank(searchTerm) || searchTerm.length() < 2) return wrappers;
        String searchPattern = '%' + String.escapeSingleQuotes(searchTerm) + '%';
        for (Contact c : [
            SELECT Id, Name, Salutation, FirstName, LastName, Email, Phone, MobilePhone,
                   Designation__c, Department, AccountId, Account.Name
            FROM   Contact
            WHERE  IsDeleted = false
              AND  (Name LIKE :searchPattern OR Email LIKE :searchPattern)
            ORDER BY Name LIMIT 50
        ]) {
            CustomerVisitFormController.ContactWrapper w = new CustomerVisitFormController.ContactWrapper(c);
            w.accountId   = c.AccountId;
            w.accountName = c.Account != null ? c.Account.Name : null;
            wrappers.add(w);
        }
        return wrappers;
    }

    public static void reparentContact(Id contactId, Id newAccountId) {
        update new Contact(Id = contactId, AccountId = newAccountId);
    }
}