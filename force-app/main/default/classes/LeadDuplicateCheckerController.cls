public without sharing class LeadDuplicateCheckerController {
    public class LeadDuplicateException extends Exception {}
    private class DuplicateMatch {
        Id recordId;
        String recordName;
        String objectApiName;
        String message;
    }

    public class DuplicateCheckResult {
        @AuraEnabled public Boolean isDuplicate;
        @AuraEnabled public Id duplicateLeadId;
        @AuraEnabled public String duplicateLeadName;
        @AuraEnabled public Id duplicateRecordId;
        @AuraEnabled public String duplicateRecordName;
        @AuraEnabled public String duplicateObjectApiName;
        @AuraEnabled public String message;
    }

    @AuraEnabled
    public static DuplicateCheckResult validateLeadDuplicate(
        Id recordId,
        String firstName,
        String lastName,
        String email,
        String phone,
        String mobilePhone,
        String relatedVendorsJson
    ) {
        DuplicateCheckResult result = new DuplicateCheckResult();
        result.isDuplicate = false;
        try {
            DuplicateMatch duplicateMatch = findDuplicateMatch(
                recordId,
                firstName,
                lastName,
                email,
                phone,
                mobilePhone,
                relatedVendorsJson
            );
            if (duplicateMatch != null) {
                result.isDuplicate = true;
                result.duplicateRecordId = duplicateMatch.recordId;
                result.duplicateRecordName = duplicateMatch.recordName;
                result.duplicateObjectApiName = duplicateMatch.objectApiName;
                result.message = duplicateMatch.message;

                if (duplicateMatch.objectApiName == 'Lead') {
                    result.duplicateLeadId = duplicateMatch.recordId;
                    result.duplicateLeadName = duplicateMatch.recordName;
                }
            }
        } catch (LeadDuplicateException ex) {
            throw new AuraHandledException(ex.getMessage());
        }
        return result;
    }

    private static DuplicateMatch findDuplicateMatch(
        Id recordId,
        String firstName,
        String lastName,
        String email,
        String phone,
        String mobilePhone,
        String relatedVendorsJson
    ) {
        Lead duplicateLead = findDuplicateLead(
            recordId,
            firstName,
            lastName,
            email,
            phone,
            mobilePhone,
            relatedVendorsJson
        );
        if (duplicateLead != null) {
            DuplicateMatch leadMatch = new DuplicateMatch();
            leadMatch.recordId = duplicateLead.Id;
            leadMatch.recordName = buildLeadName(duplicateLead.FirstName, duplicateLead.LastName);
            leadMatch.objectApiName = 'Lead';
            leadMatch.message =
                'A Lead already exists with the same name, matching email or phone, and the same related vendor selection.';
            return leadMatch;
        }

        return findDuplicateOpportunity(firstName, lastName, email, phone, mobilePhone, relatedVendorsJson);
    }

    private static Lead findDuplicateLead(
        Id recordId,
        String firstName,
        String lastName,
        String email,
        String phone,
        String mobilePhone,
        String relatedVendorsJson
    ) {
        String normalizedLastName = normalizeText(lastName);
        if (normalizedLastName == null) {
            return null;
        }
        String queryLastName = lastName.trim();

        String normalizedIncomingName = buildNormalizedName(firstName, lastName);
        String normalizedEmail = normalizeEmail(email);
        String normalizedRelatedVendors = normalizeRelatedVendorsJson(relatedVendorsJson);
        Set<String> phoneKeys = new Set<String>();
        addIfPresent(phoneKeys, normalizePhone(phone));
        addIfPresent(phoneKeys, normalizePhone(mobilePhone));

        if (normalizedIncomingName == null
            || (normalizedEmail == null && phoneKeys.isEmpty())
            || normalizedRelatedVendors == null) {
            return null;
        }

        Boolean hasRelatedVendorsField = Schema.SObjectType.Lead.fields.getMap().containsKey('Related_Vendors__c');
        if (!hasRelatedVendorsField) {
            return null;
        }

        List<Lead> candidateLeads;
        String baseQuery =
            'SELECT Id, FirstName, LastName, Email, Phone, MobilePhone, Related_Vendors__c ' +
            'FROM Lead WHERE LastName = :queryLastName AND IsConverted = false';
        if (recordId == null) {
            candidateLeads = Database.query(baseQuery + ' LIMIT 200');
        } else {
            candidateLeads = Database.query(baseQuery + ' AND Id != :recordId LIMIT 200');
        }

        Map<Id, String> fallbackRelatedVendorsByLeadId =
            buildLeadRelatedVendorsFallback(candidateLeads);

        for (Lead existingLead : candidateLeads) {
            if (buildNormalizedName(existingLead.FirstName, existingLead.LastName) != normalizedIncomingName) {
                continue;
            }

            Boolean emailMatches = normalizedEmail != null
                && normalizedEmail == normalizeEmail(existingLead.Email);

            Boolean phoneMatches = false;
            if (!phoneKeys.isEmpty()) {
                String existingPhone = normalizePhone(existingLead.Phone);
                String existingMobile = normalizePhone(existingLead.MobilePhone);
                phoneMatches = (existingPhone != null && phoneKeys.contains(existingPhone))
                    || (existingMobile != null && phoneKeys.contains(existingMobile));
            }

            String existingRelatedVendors =
                normalizeRelatedVendorsJson((String) existingLead.get('Related_Vendors__c'));
            if (existingRelatedVendors == null) {
                existingRelatedVendors = fallbackRelatedVendorsByLeadId.get(existingLead.Id);
            }
            Boolean relatedVendorsMatch =
                existingRelatedVendors != null && existingRelatedVendors == normalizedRelatedVendors;

            if ((emailMatches || phoneMatches) && relatedVendorsMatch) {
                return existingLead;
            }
        }

        return null;
    }

    private static Map<Id, String> buildLeadRelatedVendorsFallback(List<Lead> candidateLeads) {
        Map<Id, String> normalizedByLeadId = new Map<Id, String>();
        if (candidateLeads == null || candidateLeads.isEmpty() || !Schema.getGlobalDescribe().containsKey('Related_Vendor__c')) {
            return normalizedByLeadId;
        }

        Map<String, Schema.SObjectField> relatedVendorFields = Related_Vendor__c.SObjectType.getDescribe().fields.getMap();
        if (!relatedVendorFields.containsKey('Lead__c')
            || !relatedVendorFields.containsKey('Account__c')
            || !relatedVendorFields.containsKey('Products_of_Interest__c')) {
            return normalizedByLeadId;
        }

        Set<Id> leadIds = new Set<Id>();
        for (Lead candidateLead : candidateLeads) {
            if (candidateLead.Id != null) {
                leadIds.add(candidateLead.Id);
            }
        }

        if (leadIds.isEmpty()) {
            return normalizedByLeadId;
        }

        Map<Id, List<Map<String, Object>>> rowsByLeadId = new Map<Id, List<Map<String, Object>>>();
        for (Related_Vendor__c relatedVendor : [
            SELECT Lead__c, Account__c, Account__r.Name, Products_of_Interest__c
            FROM Related_Vendor__c
            WHERE Lead__c IN :leadIds
            LIMIT 2000
        ]) {
            if (relatedVendor.Lead__c == null || relatedVendor.Account__c == null) {
                continue;
            }

            if (!rowsByLeadId.containsKey(relatedVendor.Lead__c)) {
                rowsByLeadId.put(relatedVendor.Lead__c, new List<Map<String, Object>>());
            }

            List<String> productNames = new List<String>();
            if (String.isNotBlank(relatedVendor.Products_of_Interest__c)) {
                for (String productName : relatedVendor.Products_of_Interest__c.split(',')) {
                    if (String.isNotBlank(productName)) {
                        productNames.add(productName.trim());
                    }
                }
            }

            Map<String, Object> row = new Map<String, Object>();
            row.put('vendorAccountId', String.valueOf(relatedVendor.Account__c));
            row.put('vendorName', relatedVendor.Account__r != null ? relatedVendor.Account__r.Name : null);
            row.put('productNames', productNames);
            rowsByLeadId.get(relatedVendor.Lead__c).add(row);
        }

        for (Id leadId : rowsByLeadId.keySet()) {
            String normalizedJson = normalizeRelatedVendorsJson(JSON.serialize(rowsByLeadId.get(leadId)));
            if (normalizedJson != null) {
                normalizedByLeadId.put(leadId, normalizedJson);
            }
        }

        return normalizedByLeadId;
    }

    private static DuplicateMatch findDuplicateOpportunity(
        String firstName,
        String lastName,
        String email,
        String phone,
        String mobilePhone,
        String relatedVendorsJson
    ) {
        String normalizedLastName = normalizeText(lastName);
        if (normalizedLastName == null) {
            return null;
        }
        String queryLastName = lastName.trim();
        String normalizedIncomingName = buildNormalizedName(firstName, lastName);
        String normalizedEmail = normalizeEmail(email);
        String normalizedRelatedVendors = normalizeRelatedVendorsJson(relatedVendorsJson);
        Set<String> phoneKeys = new Set<String>();
        addIfPresent(phoneKeys, normalizePhone(phone));
        addIfPresent(phoneKeys, normalizePhone(mobilePhone));

        if (normalizedIncomingName == null
            || (normalizedEmail == null && phoneKeys.isEmpty())
            || normalizedRelatedVendors == null) {
            return null;
        }

        Map<String, Schema.SObjectField> opportunityFields = Opportunity.SObjectType.getDescribe().fields.getMap();
        if (!opportunityFields.containsKey('Related_Vendors__c')) {
            return null;
        }

        for (OpportunityContactRole role : [
            SELECT OpportunityId,
                   Opportunity.Name,
                   Opportunity.Related_Vendors__c,
                   Contact.FirstName,
                   Contact.LastName,
                   Contact.Email,
                   Contact.Phone,
                   Contact.MobilePhone
            FROM OpportunityContactRole
            WHERE IsPrimary = true
              AND Contact.LastName = :queryLastName
            LIMIT 2000
        ]) {
            if (role.Contact == null) {
                continue;
            }
            if (buildNormalizedName(role.Contact.FirstName, role.Contact.LastName) != normalizedIncomingName) {
                continue;
            }

            Boolean emailMatches = normalizedEmail != null
                && normalizedEmail == normalizeEmail(role.Contact.Email);

            Boolean phoneMatches = false;
            if (!phoneKeys.isEmpty()) {
                String existingPhone = normalizePhone(role.Contact.Phone);
                String existingMobile = normalizePhone(role.Contact.MobilePhone);
                phoneMatches = (existingPhone != null && phoneKeys.contains(existingPhone))
                    || (existingMobile != null && phoneKeys.contains(existingMobile));
            }

            if (!(emailMatches || phoneMatches)) {
                continue;
            }

            String existingRelatedVendors =
                normalizeRelatedVendorsJson((String) role.Opportunity.get('Related_Vendors__c'));
            if (existingRelatedVendors == null || existingRelatedVendors != normalizedRelatedVendors) {
                continue;
            }

            DuplicateMatch opportunityMatch = new DuplicateMatch();
            opportunityMatch.recordId = role.OpportunityId;
            opportunityMatch.recordName = String.isNotBlank(role.Opportunity.Name)
                ? role.Opportunity.Name
                : 'Existing Opportunity';
            opportunityMatch.objectApiName = 'Opportunity';
            opportunityMatch.message =
                'An Opportunity already exists for the same contact and related vendor selection.';
            return opportunityMatch;
        }

        return null;
    }

    private static String buildLeadName(String firstName, String lastName) {
        List<String> parts = new List<String>();
        String normalizedFirst = normalizeText(firstName);
        String normalizedLast = normalizeText(lastName);
        if (normalizedFirst != null) {
            parts.add(firstName.trim());
        }
        if (normalizedLast != null) {
            parts.add(lastName.trim());
        }
        return parts.isEmpty() ? 'Existing Lead' : String.join(parts, ' ');
    }

    private static String buildNormalizedName(String firstName, String lastName) {
        String normalizedFirst = normalizeText(firstName);
        String normalizedLast = normalizeText(lastName);
        if (normalizedLast == null) {
            return null;
        }
        return (normalizedFirst == null ? '' : normalizedFirst) + '|' + normalizedLast;
    }

    private static String normalizeText(String value) {
        if (value == null) {
            return null;
        }
        String normalized = value.trim().toLowerCase();
        return normalized == '' ? null : normalized;
    }

    private static String normalizeEmail(String value) {
        return normalizeText(value);
    }

    private static String normalizePhone(String value) {
        if (value == null) {
            return null;
        }
        String digits = value.replaceAll('[^0-9]', '');
        if (digits == '') {
            return null;
        }
        if (digits.startsWith('91') && digits.length() > 10) {
            digits = digits.substring(2);
        }
        while (digits.startsWith('0') && digits.length() > 10) {
            digits = digits.substring(1);
        }
        return digits;
    }

    private static void addIfPresent(Set<String> values, String item) {
        if (item != null) {
            values.add(item);
        }
    }

    private static String normalizeRelatedVendorsJson(String rawJson) {
        if (String.isBlank(rawJson)) {
            return null;
        }

        try {
            Object parsed = JSON.deserializeUntyped(rawJson);
            if (!(parsed instanceof List<Object>)) {
                return null;
            }

            Map<String, Map<String, Object>> normalizedByVendor = new Map<String, Map<String, Object>>();
            for (Object item : (List<Object>) parsed) {
                if (!(item instanceof Map<String, Object>)) {
                    continue;
                }

                Map<String, Object> row = (Map<String, Object>) item;
                String vendorAccountId = normalizeText((String) row.get('vendorAccountId'));
                if (vendorAccountId == null) {
                    continue;
                }

                List<String> productNames = new List<String>();
                Object rawProducts = row.get('productNames');
                if (rawProducts instanceof List<Object>) {
                    for (Object productName : (List<Object>) rawProducts) {
                        String normalizedProduct = normalizeText((String) productName);
                        if (normalizedProduct != null) {
                            productNames.add(normalizedProduct);
                        }
                    }
                }
                productNames.sort();

                Map<String, Object> normalizedRow = new Map<String, Object>();
                normalizedRow.put('vendorAccountId', vendorAccountId);
                normalizedRow.put('vendorName', normalizeText((String) row.get('vendorName')));
                normalizedRow.put('productNames', productNames);
                normalizedByVendor.put(vendorAccountId, normalizedRow);
            }

            if (normalizedByVendor.isEmpty()) {
                return null;
            }

            List<String> vendorKeys = new List<String>(normalizedByVendor.keySet());
            vendorKeys.sort();

            List<Map<String, Object>> normalizedRows = new List<Map<String, Object>>();
            for (String vendorKey : vendorKeys) {
                normalizedRows.add(normalizedByVendor.get(vendorKey));
            }
            return JSON.serialize(normalizedRows);
        } catch (Exception ex) {
            throw new LeadDuplicateException('Unable to validate duplicate Lead because Related Vendors data is invalid.');
        }
    }
}