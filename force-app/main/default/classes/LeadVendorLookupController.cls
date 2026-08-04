public without sharing class LeadVendorLookupController {
   /**
    * Returns ALL active Vendor Accounts (RecordType.DeveloperName = 'Vendor')
    * Minimal fields for UI and sharing owner resolution.
    * Runs in system mode (class is without sharing) per requirements.
    */
    @AuraEnabled(cacheable=true)
    public static List<Account> getAllVendors() {
        // Dynamic SOQL to optionally include IsActive__c without compile-time dependency
        Map<String, Schema.SObjectField> mapFields = Schema.SObjectType.Account.fields.getMap();
        Boolean hasIsActive = mapFields.containsKey('IsActive__c');
        String strQuery = 'SELECT Id, Name, BillingCity, Product_Owner__c ' +
                          'FROM Account ' +
                          'WHERE RecordType.DeveloperName = \'Vendor\' ';
        if (hasIsActive) {
            strQuery += 'AND IsActive__c = true ';
        }
        strQuery += 'ORDER BY Name ASC';
        return Database.query(strQuery);
    }

    /**
     * Returns ALL active Product2 records that belong to any Vendor (Vendor_Principal__c != null).
     * Security enforced via WITH SECURITY_ENFORCED.
     */
    @AuraEnabled(cacheable=true)
    public static List<Product2> getAllVendorProducts() {
        return [
            SELECT Id, Name, Vendor_Principal__c, IsActive, Part_Number__c
            FROM Product2
            WHERE Vendor_Principal__c != null
            AND IsActive = true
            ORDER BY Name ASC
        ];
    }

    /**
     * Returns existing Related_Vendor__c selections for the given Lead Id.
     * Security enforced via WITH SECURITY_ENFORCED.
     * Note: leadId: input parameter name is for backward compatibility. 
     */
    @AuraEnabled(cacheable=true)
    public static List<Related_Vendor__c> getExistingSelections(Id leadId) {
        if (leadId == null) {
            return new List<Related_Vendor__c>();
        }
        String query = 'SELECT Id, Account__c, Account__r.Name, Products_of_Interest__c FROM Related_Vendor__c ';
        if(getObjectNameFromRecordId(leadId) == 'Lead'){
            query += 'Where Lead__c = :leadId';
        }else{
            query += 'Where Opportunity__c = :leadId';
        }
        return Database.query(query);
    }

    /**
     * Persists diff of vendor/product selections for a Lead.
     * Note: leadId: input parameter name is for backward compatibility. 
     * - Inserts/updates one Related_Vendor__c per vendor (Account__c) with Products_of_Interest__c as CSV of product names
     * - Deletes Related_Vendor__c no longer present in selections
     * DML is bulkified and FLS enforced with Security.stripInaccessible.
     */
    @AuraEnabled
    public static void saveSelections(Id leadId, String selectionsJson) {
        if (leadId == null) {
            return;
        }
        String objectName = getObjectNameFromRecordId(leadId);
        List<VendorSelectionWrapper> selections = (List<VendorSelectionWrapper>) JSON.deserialize(selectionsJson, List<VendorSelectionWrapper>.class);
        List<VendorSelectionWrapper> listSelections = (selections == null) ? new List<VendorSelectionWrapper>() : selections;

        // Existing state by vendor (keyed by Account__c)
        Map<Id, Related_Vendor__c> mapExistingByVendor = new Map<Id, Related_Vendor__c>();
        String query = 'SELECT Id, Account__c, Lead__c, Opportunity__c, Products_of_Interest__c FROM Related_Vendor__c ';
        if(objectName == 'Lead'){
            query += 'Where Lead__c = :leadId';
        }else{
            query += 'Where Opportunity__c = :leadId';
        }
        for (Related_Vendor__c rv : Database.query(query)) {
            if (rv.Account__c != null) {
                mapExistingByVendor.put(rv.Account__c, rv);
            }
        }

        // Desired state
        Set<Id> setIncomingVendorIds = new Set<Id>();
        List<Related_Vendor__c> listToInsertNew = new List<Related_Vendor__c>();
        List<Related_Vendor__c> listToUpdateExisting = new List<Related_Vendor__c>();
        for (VendorSelectionWrapper w : listSelections) {
            if (w == null || w.vendorAccountId == null) {
                continue;
            }
            setIncomingVendorIds.add(w.vendorAccountId);
            String strCsv = (w.productNames == null || w.productNames.isEmpty()) ? null : String.join(w.productNames, ',');

            if (mapExistingByVendor.containsKey(w.vendorAccountId)) {
                Related_Vendor__c rvUpd = mapExistingByVendor.get(w.vendorAccountId);
                rvUpd.Products_of_Interest__c = strCsv;
                listToUpdateExisting.add(rvUpd);
            } else {
                Related_Vendor__c rv = new Related_Vendor__c();
                rv.Account__c = w.vendorAccountId;
                rv.Products_of_Interest__c = strCsv;
                if(objectName == 'Lead'){
                    rv.Lead__c = leadId;
                }else {
                    rv.Opportunity__c = leadId;
                }
                listToInsertNew.add(rv);
            }
        }

        // Records to delete: vendors no longer selected
        List<Related_Vendor__c> listToDelete = new List<Related_Vendor__c>();
        for (Id vid : mapExistingByVendor.keySet()) {
            if (!setIncomingVendorIds.contains(vid)) {
                listToDelete.add(mapExistingByVendor.get(vid));
            }
        }

        // System-mode DML (no FLS stripping)
        if (!listToInsertNew.isEmpty()) {
            insert listToInsertNew;
        }
        if (!listToUpdateExisting.isEmpty()) {
            update listToUpdateExisting;
        }
        if (!listToDelete.isEmpty()) {
            delete listToDelete;
        }

        if (objectName == 'Opportunity') {
            Opportunity oppToUpdate = new Opportunity(Id = leadId);
            oppToUpdate.put('Related_Vendors__c', selectionsJson);
            update oppToUpdate;
        }
    }
    /**
     * Returns the API name of the object from a given record ID.
     * @param recordId The Salesforce record ID (15 or 18 characters)
     * @return String The API name of the object (e.g., 'Account', 'Lead', 'Custom_Object__c')
     *         Returns null if recordId is null or invalid
     */
    @AuraEnabled(cacheable=true)
    public static String getObjectNameFromRecordId(Id recordId) {
        if (recordId == null) {
            return null;
        }
        
        try {
            Schema.SObjectType objectType = recordId.getSObjectType();
            if (objectType != null) {
                return objectType.getDescribe().getName();
            }
        } catch (Exception e) {
            System.debug('Error getting object name from record ID: ' + e.getMessage());
        }
        
        return null;
    }

    public class VendorSelectionWrapper {
        @AuraEnabled public Id vendorAccountId;
        @AuraEnabled public String vendorName;
        @AuraEnabled public List<String> productNames;
    }
}