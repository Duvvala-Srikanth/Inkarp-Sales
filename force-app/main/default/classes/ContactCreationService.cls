public with sharing class ContactCreationService {

    public class ContactCreationInput {
        @InvocableVariable(required=true) public Id accountId;
        @InvocableVariable(required=false) public String salutation;
        @InvocableVariable(required=false) public String firstName;
        @InvocableVariable(required=false) public String lastName;
        @InvocableVariable(required=false) public String email;
        @InvocableVariable(required=false) public String mobilePhone;
        @InvocableVariable(required=false) public String phone;
        @InvocableVariable(required=false) public String department;
    }

    public class ContactCreationOutput {
        @InvocableVariable public Id contactId;
        @InvocableVariable public String contactName;
        @InvocableVariable public Boolean wasExisting;
    }

    @InvocableMethod(label='Create or Match Contact from Lead')
    public static List<ContactCreationOutput> createOrMatch(List<ContactCreationInput> listInputs) {
        List<ContactCreationOutput> listOutputs = new List<ContactCreationOutput>();
        if (listInputs == null || listInputs.isEmpty()) {
            return listOutputs;
        }

        for (ContactCreationInput input : listInputs) {
            listOutputs.add(processSingle(input));
        }
        return listOutputs;
    }

    public static ContactCreationOutput findExisting(
        Id accountId,
        String firstName,
        String lastName,
        String email,
        String mobilePhone,
        String phone,
        String department
    ) {
        ContactCreationInput input = new ContactCreationInput();
        input.accountId = accountId;
        input.firstName = firstName;
        input.lastName = lastName;
        input.email = email;
        input.mobilePhone = mobilePhone;
        input.phone = phone;
        input.department = department;
        return findExistingOnly(input);
    }

    public static ContactCreationOutput createOrMatchSingle(ContactCreationInput input) {
        return processSingle(input);
    }

    private static ContactCreationOutput processSingle(ContactCreationInput input) {
        ContactCreationOutput existing = findExistingOnly(input);
        if (existing != null) {
            Contact matched = [
                SELECT Id, FirstName, LastName, Email, MobilePhone, Phone, Department,
                       Created_Via_Lead_Conversion__c
                FROM Contact
                WHERE Id = :existing.contactId
                LIMIT 1
            ];

            Contact updateContact = new Contact(Id = matched.Id);
            Boolean hasChanges = false;

            if (String.isNotBlank(input.firstName) && matched.FirstName != input.firstName) {
                updateContact.FirstName = input.firstName;
                hasChanges = true;
            }
            String targetLastName = buildLastName(input);
            if (String.isNotBlank(targetLastName) && matched.LastName != targetLastName) {
                updateContact.LastName = targetLastName;
                hasChanges = true;
            }
            if (String.isNotBlank(input.email) && matched.Email != input.email) {
                updateContact.Email = input.email;
                hasChanges = true;
            }
            if (String.isNotBlank(input.mobilePhone) && matched.MobilePhone != input.mobilePhone) {
                updateContact.MobilePhone = input.mobilePhone;
                hasChanges = true;
            }
            if (String.isNotBlank(input.phone) && matched.Phone != input.phone) {
                updateContact.Phone = input.phone;
                hasChanges = true;
            }
            if (String.isNotBlank(input.department) && matched.Department != input.department) {
                updateContact.Department = input.department;
                hasChanges = true;
            }
            if (matched.Created_Via_Lead_Conversion__c != true) {
                updateContact.Created_Via_Lead_Conversion__c = true;
                hasChanges = true;
            }

            if (hasChanges) {
                update updateContact;
            }

            return existing;
        }

        Contact newContact = new Contact(
            AccountId = input.accountId,
            Salutation = input.salutation,
            FirstName = input.firstName,
            LastName = buildLastName(input),
            Email = input.email,
            MobilePhone = input.mobilePhone,
            Phone = input.phone,
            Department = input.department,
            Created_Via_Lead_Conversion__c = true
        );
        insert newContact;

        ContactCreationOutput output = new ContactCreationOutput();
        output.contactId = newContact.Id;
        output.contactName = queryContactName(newContact.Id);
        output.wasExisting = false;
        return output;
    }

    private static ContactCreationOutput findExistingOnly(ContactCreationInput input) {
        if (input == null || input.accountId == null) {
            return null;
        }

        Contact matched = null;
        if (String.isNotBlank(input.email) && String.isNotBlank(input.mobilePhone)) {
            List<Contact> listExact = [
                SELECT Id, Name
                FROM Contact
                WHERE AccountId = :input.accountId
                AND Email = :input.email
                AND MobilePhone = :input.mobilePhone
                LIMIT 1
            ];
            if (!listExact.isEmpty()) {
                matched = listExact[0];
            }
        }

        if (matched == null && String.isNotBlank(input.email)) {
            List<Contact> listByEmail = [
                SELECT Id, Name
                FROM Contact
                WHERE AccountId = :input.accountId
                AND Email = :input.email
                LIMIT 1
            ];
            if (!listByEmail.isEmpty()) {
                matched = listByEmail[0];
            }
        }

        if (matched == null && String.isNotBlank(input.mobilePhone)) {
            List<Contact> listByMobile = [
                SELECT Id, Name
                FROM Contact
                WHERE AccountId = :input.accountId
                AND MobilePhone = :input.mobilePhone
                LIMIT 1
            ];
            if (!listByMobile.isEmpty()) {
                matched = listByMobile[0];
            }
        }

        if (matched == null) {
            return null;
        }

        ContactCreationOutput output = new ContactCreationOutput();
        output.contactId = matched.Id;
        output.contactName = matched.Name;
        output.wasExisting = true;
        return output;
    }

    private static String buildLastName(ContactCreationInput input) {
        if (String.isNotBlank(input.lastName)) {
            return input.lastName;
        }
        return String.isNotBlank(input.firstName) ? input.firstName : 'Lead Contact';
    }

    private static String queryContactName(Id contactId) {
        return [SELECT Name FROM Contact WHERE Id = :contactId LIMIT 1].Name;
    }
}