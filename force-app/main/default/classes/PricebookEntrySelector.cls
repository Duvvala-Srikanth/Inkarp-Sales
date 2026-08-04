public without sharing class PricebookEntrySelector {
    /**
     * Search active PricebookEntries within a price book with optional search across Product Name or Code
     * Pagination supported via pageSize and pageNumber (1-based)
     * Dynamically includes additional Product2 fields if they exist to mimic standard Add Products grid.
     */
    public static List<PricebookEntry> searchByPricebook(Id idPricebook, String strSearch, Integer intPageSize, Integer intPageNumber) {
        if (idPricebook == null) {
            return new List<PricebookEntry>();
        }
        Integer intLimit = (intPageSize == null || intPageSize <= 0) ? 50 : intPageSize;
        Integer intPage = (intPageNumber == null || intPageNumber <= 0) ? 1 : intPageNumber;
        Integer intOffset = (intPage - 1) * intLimit;

        String strLike = null;
        if (String.isNotBlank(strSearch)) {
            strLike = '%' + String.escapeSingleQuotes(strSearch.trim()) + '%';
        }

        // Build dynamic Product2 projection safely
        Map<String, Schema.SObjectField> prodFieldMap = Schema.SObjectType.Product2.fields.getMap();
        List<String> product2Cols = new List<String>{
            'Product2.Id', 'Product2.Name', 'Product2.ProductCode', 'Product2.Family'
        };
        if (prodFieldMap.containsKey('Part_Number__c')) product2Cols.add('Product2.Part_Number__c');
        if (prodFieldMap.containsKey('Vendor_Name__c')) product2Cols.add('Product2.Vendor_Name__c');
        if (prodFieldMap.containsKey('Product_Category__c')) product2Cols.add('Product2.Product_Category__c');
        if (prodFieldMap.containsKey('Product_Sub_Category__c')) product2Cols.add('Product2.Product_Sub_Category__c');

        String baseQuery =
            'SELECT Id, UnitPrice, CurrencyIsoCode, ' +
            String.join(product2Cols, ', ') + ' ' +
            'FROM PricebookEntry ' +
            'WHERE IsActive = true ' +
            'AND Pricebook2Id = :idPricebook ' +
            'AND Product2.IsActive = true ';

        if (strLike != null) {
            baseQuery += 'AND (Product2.Name LIKE :strLike OR Product2.ProductCode LIKE :strLike) ';
        }

        // Place WITH USER_MODE before ORDER/LIMIT/OFFSET to satisfy SOQL grammar
        baseQuery += 'ORDER BY Product2.Name ASC LIMIT :intLimit OFFSET :intOffset';

        return Database.query(baseQuery);
    }

    /**
     * Get PricebookEntry rows by Id set (always returns essential columns; optional columns omitted)
     */
    public static List<PricebookEntry> getByIds(Set<Id> setPbeIds) {
        if (setPbeIds == null || setPbeIds.isEmpty()) {
            return new List<PricebookEntry>();
        }
        return [
            SELECT Id, UnitPrice, CurrencyIsoCode,
                   Product2.Id, Product2.Name, Product2.ProductCode, Product2.Family
            FROM PricebookEntry
            WHERE Id IN :setPbeIds
        ];
    }
}