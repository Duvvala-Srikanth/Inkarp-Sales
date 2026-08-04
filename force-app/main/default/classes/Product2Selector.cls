public without sharing class Product2Selector {
    /**
     * Search active Product2 records but ensure a matching active PricebookEntry exists for provided Price Book.
     * Returns Product2 with a single child PricebookEntry (UnitPrice/Currency/Id) for the selected Price Book.
     * Supports paging with pageSize and pageNumber (1-based).
     * Optionally filters by CurrencyIsoCode when strCurrency is provided.
     */
    public static List<Product2> searchByPricebook(
        Id idPricebook,
        String strSearch,
        Integer intPageSize,
        Integer intPageNumber,
        String strCurrency,
        Set<Id> setVendorIds
    ) {
        if (idPricebook == null) {
            return new List<Product2>();
        }

        Integer intLimit  = (intPageSize == null || intPageSize <= 0) ? 50 : intPageSize;
        Integer intPage   = (intPageNumber == null || intPageNumber <= 0) ? 1 : intPageNumber;
        Integer intOffset = (intPage - 1) * intLimit;

        // If vendor filter is requested but no vendors found, return empty
        if (setVendorIds != null && setVendorIds.isEmpty()) {
            return new List<Product2>();
        }

        String strLike = null;
        if (String.isNotBlank(strSearch)) {
            strLike = '%' + String.escapeSingleQuotes(strSearch.trim()) + '%';
        }

        // Build dynamic column list based on what exists in the org
        Map<String, Schema.SObjectField> prodFieldMap = Schema.SObjectType.Product2.fields.getMap();
        List<String> cols = new List<String>{ 'Id', 'Name', 'ProductCode', 'Family' };
        if (prodFieldMap.containsKey('Part_Number__c'))        cols.add('Part_Number__c');
        if (prodFieldMap.containsKey('Vendor_Name__c'))        cols.add('Vendor_Name__c');
        if (prodFieldMap.containsKey('Product_Category__c'))   cols.add('Product_Category__c');
        if (prodFieldMap.containsKey('Product_Sub_Category__c')) cols.add('Product_Sub_Category__c');
        // Include Vendor Principal lookup and its Name if field exists
        if (prodFieldMap.containsKey('Vendor_Principal__c')) {
            cols.add('Vendor_Principal__c');
            cols.add('Vendor_Principal__r.Name');
        }
        if (prodFieldMap.containsKey('Maximum_Discount_Allowed__c')) cols.add('Maximum_Discount_Allowed__c');

        String selectCols = String.join(cols, ', ');

        // ── PricebookEntries subquery ─────────────────────────────────────
        // If currency provided, filter PBE by currency so the returned
        // UnitPrice/CurrencyIsoCode belongs to the correct currency entry
        String pbeSubquery =
            '(SELECT Id, UnitPrice, CurrencyIsoCode ' +
            ' FROM PricebookEntries ' +
            ' WHERE Pricebook2Id = :idPricebook AND IsActive = true ';
        if (String.isNotBlank(strCurrency)) {
            pbeSubquery += ' AND CurrencyIsoCode = :strCurrency ';
        }
        pbeSubquery += ' ORDER BY UnitPrice ASC LIMIT 1)';

        // ── Semi-join to ensure product has a PBE in this pricebook ──────
        // If currency provided, also restrict the semi-join by currency
        // so products with NO entry in that currency are excluded entirely
        String semiJoin =
            'AND Id IN (' +
            '   SELECT Product2Id FROM PricebookEntry ' +
            '   WHERE Pricebook2Id = :idPricebook AND IsActive = true ';
        if (String.isNotBlank(strCurrency)) {
            semiJoin += ' AND CurrencyIsoCode = :strCurrency ';
        }
        semiJoin += ') ';

        // ── Build full SOQL ───────────────────────────────────────────────
        String soql =
            'SELECT ' + selectCols + ', ' + pbeSubquery + ' ' +
            'FROM Product2 ' +
            'WHERE IsActive = true ';

        if (strLike != null) {
    List<String> searchClauses = new List<String>{ 'Name LIKE :strLike', 'ProductCode LIKE :strLike' };
    if (prodFieldMap.containsKey('Part_Number__c'))  searchClauses.add('Part_Number__c LIKE :strLike');
    if (prodFieldMap.containsKey('Vendor_Name__c'))  searchClauses.add('Vendor_Name__c LIKE :strLike');
    soql += 'AND (' + String.join(searchClauses, ' OR ') + ') ';
}

        // Filter by Vendor (Account) linked on Product2 if provided
        if (setVendorIds != null && !setVendorIds.isEmpty() && prodFieldMap.containsKey('Vendor_Principal__c')) {
            soql += 'AND Vendor_Principal__c IN :setVendorIds ';
        }

        soql += semiJoin;
        soql += 'ORDER BY Name ASC LIMIT :intLimit OFFSET :intOffset';

        return Database.query(soql);
    }
}