public without sharing class OpportunityQuoteProductService {

    // Wrapper for extended Quote options to avoid exceeding 32-parameter limit
    public class ExtraQuoteOptions {
        public String additionalAmcAfterWarranty;
        public String transportationCharges;
        public String additionalWarrantyTerms;
        public String quotationTerms;

        public Boolean includeIqoq;
        public Boolean includePq;
        public Boolean includeAmc;
        public Boolean includeTransportation;
        public Boolean includeAdditionalWarranty;

        public String enterIqoqValue;
        public String enterPqValue;
        public String enterAmcNoOfMonths;  // "Enter No of Months"
        public String enterAmcValue2;      // AMC Enter Value
        public String transportationChargesValue;
        public String additionalWarrantyTermsValue;
        public String enterNoOfYears;
        public Date poDate;
        public String placeOfSupply;
    }

    public static List<Pricebook2> getActivePricebooks() {
        return Pricebook2Selector.getActive();
    }

    public static List<QuoteProductDTO.ProductRowDTO> searchProducts(Id idPricebook, String strSearch, Integer intPageSize, Integer intPageNumber, Id idOpportunity) {
        String oppCurrency = null;
        // Null by default; only populate when Opportunity context is provided
        Set<Id> setVendorIds = null;

        if (idOpportunity != null) {
            // Get Opportunity currency
            List<Opportunity> opps = [SELECT CurrencyIsoCode FROM Opportunity WHERE Id = :idOpportunity LIMIT 1];
            if (!opps.isEmpty()) {
                oppCurrency = opps[0].CurrencyIsoCode;
            }

            // Get vendors from junction: Related_Vendor__c (Account__c is the vendor)
            // If no related vendors exist, we intentionally return no products
            setVendorIds = new Set<Id>();
            for (Related_Vendor__c rv : [
                SELECT Account__c
                FROM Related_Vendor__c
                WHERE Opportunity__c = :idOpportunity
                AND Account__c != null
            ]) {
                setVendorIds.add(rv.Account__c);
            }
        }

        // If in Opportunity context AND vendor list is empty, return no results.
        // For contexts like Optional Product Picker (no Opportunity), show all products.
        if (idOpportunity != null && (setVendorIds == null || setVendorIds.isEmpty())) {
            return new List<QuoteProductDTO.ProductRowDTO>();
        }

        // Pass vendor filter only when present; null disables vendor filtering in selector
        List<Product2> listProducts = Product2Selector.searchByPricebook(
            idPricebook, strSearch, intPageSize, intPageNumber, oppCurrency, setVendorIds
        );
        List<QuoteProductDTO.ProductRowDTO> listRows = new List<QuoteProductDTO.ProductRowDTO>();
        for (Product2 p : listProducts) {
            QuoteProductDTO.ProductRowDTO row = new QuoteProductDTO.ProductRowDTO();
            PricebookEntry pbe = (p.PricebookEntries != null && !p.PricebookEntries.isEmpty()) ? p.PricebookEntries[0] : null;
            row.pricebookEntryId = (pbe != null) ? pbe.Id : null;
            row.productName = p != null ? p.Name : null;
            row.productCode = p != null ? p.ProductCode : null;
            row.unitPrice = (pbe != null) ? pbe.UnitPrice : null;
            row.currencyIsoCode = (pbe != null) ? pbe.CurrencyIsoCode : null;
            try { row.partNumber = (String)p.get('Part_Number__c'); } catch (Exception e) {}
            try { row.vendorName = (String)p.get('Vendor_Name__c'); } catch (Exception e) {}
            try { row.vendorPrincipalName = (p.Vendor_Principal__r != null) ? p.Vendor_Principal__r.Name : null; } catch (Exception e) {}
            try { row.productCategory = (String)p.get('Product_Category__c'); } catch (Exception e) {}
            try { row.productSubCategory = (String)p.get('Product_Sub_Category__c'); } catch (Exception e) {}
            try { row.maximumDiscountAllowed = (Decimal)p.get('Maximum_Discount_Allowed__c'); } catch (Exception e) {}
            row.listPrice = row.unitPrice;
            if (row.pricebookEntryId != null) listRows.add(row);
        }
        return listRows;
    }

    public static QuoteProductDTO.UpsertResult upsertAll(Id idOpportunity, Id idPricebook, List<QuoteProductDTO.SelectionDTO> listSelections, Boolean isCustomLP) {
        return upsertAll(
            idOpportunity, idPricebook, listSelections, isCustomLP,
            null, // listFocItems
            null, // listOptionalItems
            null, // strPaymentTerms
            null, // idQuote
            null, // strQuotationType
            null, // strIqOq
            null, // strPq
            null, // strPoNumber
            null, // strPoValue
            null, // strQuoteFileName
            null, // strQuoteFileBase64
            null, // strDeliveryTerms
            null, // strWarrantyTerms
            null, // strAmc
            null, // strQuoteSubject
            null  // extras
        );
    }

    public static QuoteProductDTO.UpsertResult upsertAll(Id idOpportunity, Id idPricebook, List<QuoteProductDTO.SelectionDTO> listSelections, Boolean isCustomLP, List<QuoteProductDTO.FocItemDTO> listFocItems, List<QuoteProductDTO.OptionalItemDTO> listOptionalItems, String strPaymentTerms) {
        return upsertAll(
            idOpportunity, idPricebook, listSelections, isCustomLP,
            listFocItems, listOptionalItems, strPaymentTerms,
            null, // idQuote
            null, // strQuotationType
            null, // strIqOq
            null, // strPq
            null, // strPoNumber
            null, // strPoValue
            null, // strQuoteFileName
            null, // strQuoteFileBase64
            null, // strDeliveryTerms
            null, // strWarrantyTerms
            null, // strAmc
            null, // strQuoteSubject
            null  // extras
        );
    }

    public static QuoteProductDTO.UpsertResult upsertAll(
        Id idOpportunity, Id idPricebook,
        List<QuoteProductDTO.SelectionDTO> listSelections, Boolean isCustomLP,
        List<QuoteProductDTO.FocItemDTO> listFocItems, List<QuoteProductDTO.OptionalItemDTO> listOptionalItems,
        String strPaymentTerms, Id idQuote, String strQuotationType, String strIqOq, String strPq,
        String strPoNumber, String strPoValue, String strQuoteFileName, String strQuoteFileBase64, String strDeliveryTerms,
        String strWarrantyTerms,
        String strAmc,
        String strQuoteSubject,
        ExtraQuoteOptions extras
    ) {
        if (idQuote != null) {
            List<Opportunity> listOpps = [SELECT Id, Name, Pricebook2Id, CurrencyIsoCode, OwnerId, Place_of_Supply__c, Po_Number__c, Po_Value__c, PO_Date__c FROM Opportunity WHERE Id = :idOpportunity LIMIT 1];
            if (listOpps.isEmpty()) {
                QuoteProductDTO.UpsertResult empty = new QuoteProductDTO.UpsertResult();
                empty.quoteLineItemIds = new List<Id>(); empty.opportunityLineItemIds = new List<Id>(); empty.focRecordIds = new List<Id>();
                return empty;
            }
            return upsertAllEdit(
                idQuote, listOpps[0], idPricebook,
                listSelections, isCustomLP, listFocItems, listOptionalItems,
                strPaymentTerms, strQuotationType, strIqOq, strPq,
                strPoNumber, strPoValue, strQuoteFileName, strQuoteFileBase64,
                strDeliveryTerms, strWarrantyTerms, strAmc, strQuoteSubject,
                extras
            );
        }

        QuoteProductDTO.UpsertResult out = new QuoteProductDTO.UpsertResult();
        out.quoteLineItemIds = new List<Id>(); out.opportunityLineItemIds = new List<Id>(); out.focRecordIds = new List<Id>();
        if (idOpportunity == null || idPricebook == null) return out;

        Boolean hasSelections = (listSelections != null && !listSelections.isEmpty());
        Boolean hasFoc = (listFocItems != null && !listFocItems.isEmpty());
        Boolean hasOptional = (listOptionalItems != null && !listOptionalItems.isEmpty());
        out.receivedSelectionCount = (listSelections == null) ? 0 : listSelections.size();

        if (hasSelections) {
            Integer intMissingPbe = 0; List<String> listSamples = new List<String>(); Integer i = 0;
            for (QuoteProductDTO.SelectionDTO s : listSelections) {
                if (s == null || s.pricebookEntryId == null) intMissingPbe++;
                if (i < 3) listSamples.add('Sel[' + i + ']{pbe=' + String.valueOf(s == null ? null : s.pricebookEntryId) + ', qty=' + String.valueOf(s == null ? null : s.quantity) + '}');
                i++;
            }
            if (intMissingPbe == out.receivedSelectionCount) out.message = (out.message == null ? '' : out.message + '\n') + 'All selections arrived without PricebookEntryId. Samples: ' + String.join(listSamples, ', ');
            else if (intMissingPbe > 0) out.message = (out.message == null ? '' : out.message + '\n') + intMissingPbe + ' of ' + out.receivedSelectionCount + ' selections missing PricebookEntryId.';
        }

        if (!hasSelections && !hasFoc && !hasOptional) { out.message = 'No products were selected.'; return out; }
        if (!Schema.sObjectType.QuoteLineItem.isCreateable()) throw new SecurityException('User lacks create permission on Quote Line Item.');
        if (!Schema.sObjectType.OpportunityLineItem.isCreateable()) throw new SecurityException('User lacks create permission on Opportunity Line Item.');

        List<Opportunity> listOpps = [SELECT Id, Name, Pricebook2Id, CurrencyIsoCode, OwnerId, Place_of_Supply__c, Po_Number__c, Po_Value__c, PO_Date__c FROM Opportunity WHERE Id = :idOpportunity LIMIT 1];
        if (listOpps.isEmpty()) return out;
        Opportunity opp = listOpps[0];
        String oppCurrency = opp.CurrencyIsoCode;
        if (opp.Pricebook2Id == null || opp.Pricebook2Id != idPricebook) { update new Opportunity(Id = opp.Id, Pricebook2Id = idPricebook); opp.Pricebook2Id = idPricebook; }

        // ── Resolve FOC brand/price maps ──────────────────────────────────
        Map<Id, String> mapProdBrandById2 = new Map<Id, String>();
        Map<Id, Decimal> mapFocUnitPriceByProd = new Map<Id, Decimal>();
        if (hasFoc) {
            Set<Id> setInkarpProdIds2 = new Set<Id>();
            for (QuoteProductDTO.FocItemDTO ftmp : listFocItems) { if (ftmp != null && ftmp.inkarpFOC == true && ftmp.productId != null) setInkarpProdIds2.add(ftmp.productId); }
            if (!setInkarpProdIds2.isEmpty()) {
                for (Product2 p2 : [SELECT Id, Name, Vendor_Principal__c, Vendor_Principal__r.Name FROM Product2 WHERE Id IN :setInkarpProdIds2]) {
                    String vn = (p2.Vendor_Principal__r != null) ? p2.Vendor_Principal__r.Name : null;
                    mapProdBrandById2.put(p2.Id, String.isNotBlank(vn) ? vn : p2.Name);
                }
                for (PricebookEntry pb : [SELECT Product2Id, UnitPrice FROM PricebookEntry WHERE Pricebook2Id = :idPricebook AND IsActive = true AND Product2Id IN :setInkarpProdIds2 AND CurrencyIsoCode = :oppCurrency]) {
                    if (!mapFocUnitPriceByProd.containsKey(pb.Product2Id)) mapFocUnitPriceByProd.put(pb.Product2Id, pb.UnitPrice);
                }
            }
        }

        // ── Build Quote ───────────────────────────────────────────────────
        Quote q = new Quote();
        q.Name = (opp.Name != null ? opp.Name : 'Opportunity') + ' - Quote';
        q.OpportunityId = opp.Id; q.Pricebook2Id = idPricebook;
        try { q.put('Custom_LP_On_Quote__c', isCustomLP == true ? 'Yes' : 'No'); } catch (Exception e) {}
        try { if (String.isNotBlank(strPaymentTerms)) q.put('New_Payment_Terms__c', strPaymentTerms); } catch (Exception e) {}
        try { if (String.isNotBlank(strQuotationType)) q.put('Quotation_Type__c', strQuotationType); } catch (Exception e) {}
        try { if (extras != null && String.isNotBlank(extras.quotationTerms)) q.put('Quotation_Terms__c', extras.quotationTerms); } catch (Exception e) {}
        try { if (String.isNotBlank(strIqOq)) q.put('IQ_OQ__c', strIqOq); } catch (Exception e) {}
        try { if (String.isNotBlank(strPq)) q.put('PQ__c', strPq); } catch (Exception e) {}
        try { q.put('Po_Number__c', strPoNumber); } catch (Exception e) {}
        try { q.put('Po_Value__c', parseDecimal(strPoValue)); } catch (Exception e) {}
        try { q.put('PO_Date__c', (extras != null && extras.poDate != null) ? extras.poDate : (Date)opp.get('PO_Date__c')); } catch (Exception e) {}
        try { q.put('Sales_In_Charge__c', opp.OwnerId); } catch (Exception e) {}
        try {
            String strResolvedPlaceOfSupply = (extras != null && String.isNotBlank(extras.placeOfSupply))
                ? extras.placeOfSupply
                : ('FC'.equalsIgnoreCase(strQuotationType) ? 'Direct Supply' : opp.Place_of_Supply__c);
            q.put('Place_of_Supply__c', strResolvedPlaceOfSupply);
        } catch (Exception e) {}
        try { if (String.isNotBlank(strDeliveryTerms)) q.put('Delivery_Terms__c', strDeliveryTerms); } catch (Exception e) {}
        try { if (String.isNotBlank(strWarrantyTerms)) q.put('Warranty_Terms__c', strWarrantyTerms); } catch (Exception e) {}
        try { if (String.isNotBlank(strQuoteSubject)) q.put('Quote_Subject__c', strQuoteSubject); } catch (Exception e) {}
        // New UI fields on create (via extras)
        try { if (extras != null && String.isNotBlank(extras.additionalAmcAfterWarranty)) q.put('Additional_AMC_After_Warranty_Period__c', extras.additionalAmcAfterWarranty); } catch (Exception e) {}
        try { if (extras != null && String.isNotBlank(extras.transportationCharges)) q.put('Transportation_Charges__c', extras.transportationCharges); } catch (Exception e) {}
        try { if (extras != null && String.isNotBlank(extras.additionalWarrantyTerms)) q.put('Additional_Warranty_Terms__c', extras.additionalWarrantyTerms); } catch (Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_IQ_OQ__c', extras.includeIqoq == true); } catch (Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_PQ__c', extras.includePq == true); } catch (Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_AMC__c', extras.includeAmc == true); } catch (Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_Transportation_Charges__c', extras.includeTransportation == true); } catch (Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_Additional_Warranty__c', extras.includeAdditionalWarranty == true); } catch (Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterIqoqValue)) {
                Decimal d = parseDecimal(extras.enterIqoqValue);
                if (d != null) q.put('Enter_ValueIQOQ__c', d);
            }
        } catch (Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterPqValue)) {
                Decimal d = parseDecimal(extras.enterPqValue);
                if (d != null) q.put('Enter_ValuePQ__c', d);
            }
        } catch (Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterAmcValue2)) {
                Decimal d = parseDecimal(extras.enterAmcValue2);
                if (d != null) q.put('Enter_ValueAMC__c', d);
            }
        } catch (Exception e) {}
        // Persist AMC__c directly from Enter No of Months (Number field)
        try {
            if (extras != null) {
                Decimal decAmcMonths = parseDecimal(extras.enterAmcNoOfMonths);
                q.put('AMC__c', decAmcMonths);
            }
        } catch (Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.transportationChargesValue)) {
                Decimal d = parseDecimal(extras.transportationChargesValue);
                if (d != null) q.put('Transportation_Charges_Value__c', d);
            }
        } catch (Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.additionalWarrantyTermsValue)) {
                Decimal d = parseDecimal(extras.additionalWarrantyTermsValue);
                if (d != null) q.put('Additional_Warranty_Terms_Value__c', d);
            }
        } catch (Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterNoOfYears)) {
                Decimal d = parseDecimal(extras.enterNoOfYears);
                if (d != null) q.put('Enter_No_of_Years__c', d);
            }
        } catch (Exception e) {}
        // ── Map primary Opportunity Contact Role → Quote ContactId + Email ─
        try {
            Map<String, Object> contactInfo = getPrimaryContactInfo(opp.Id);
            if (contactInfo.get('contactId') != null) q.put('ContactId', (Id) contactInfo.get('contactId'));
            if (contactInfo.get('email') != null) q.put('Email', (String) contactInfo.get('email'));
        } catch (Exception e) {}

        // ── Build Optional JSON ───────────────────────────────────────────
        try {
            if (hasOptional) {
                Set<Id> setPbeOpt = new Set<Id>();
                for (QuoteProductDTO.OptionalItemDTO oi : listOptionalItems) { if (oi != null && oi.productId == null && oi.pricebookEntryId != null) setPbeOpt.add(oi.pricebookEntryId); }
                Map<Id, PricebookEntry> mapOptPbe = setPbeOpt.isEmpty() ? new Map<Id, PricebookEntry>() : new Map<Id, PricebookEntry>(PricebookEntrySelector.getByIds(setPbeOpt));
                List<Map<String,Object>> listOptPayload = new List<Map<String,Object>>();
                for (QuoteProductDTO.OptionalItemDTO opt : listOptionalItems) {
                    if (opt == null) continue;
                    Id prodId = opt.productId;
                    if (prodId == null && opt.pricebookEntryId != null) { PricebookEntry pb = mapOptPbe.get(opt.pricebookEntryId); if (pb != null) prodId = pb.Product2Id; }
                    Map<String,Object> m = new Map<String,Object>();
                    m.put('productId', prodId); m.put('productName', opt.productName); m.put('productCode', opt.productCode);
                    m.put('quantity', opt.quantity); m.put('unitPrice', opt.unitPrice); m.put('brand', opt.brand);
                    m.put('description', opt.description); m.put('pricebookEntryId', opt.pricebookEntryId);
                    m.put('includeInQuote', opt.includeInQuote != false);
                    listOptPayload.add(m);
                }
                try { q.put('Optional_Products__c', JSON.serialize(listOptPayload)); } catch (Exception ignoreOptionalField) {}
            }
        } catch (Exception exIgnore2) {}

        // ── Insert Quote ──────────────────────────────────────────────────
        insert q;
        out.quoteId = q.Id;

        // ── Quote file upload ─────────────────────────────────────────────
        if (String.isNotBlank(strQuoteFileBase64) && String.isNotBlank(strQuoteFileName)) {
            try {
                ContentVersion cv = new ContentVersion();
                cv.Title = strQuoteFileName; cv.PathOnClient = strQuoteFileName;
                cv.VersionData = EncodingUtil.base64Decode(strQuoteFileBase64);
                cv.FirstPublishLocationId = q.Id;
                insert cv;
            } catch (Exception e) { System.debug('Quote file upload failed: ' + e.getMessage()); }
        }

        // ── Insert FOC Records ────────────────────────────────────────────
        if (hasFoc) {
            List<Free_Of_Cost_Supplies__c> focToInsert = new List<Free_Of_Cost_Supplies__c>();
            for (QuoteProductDTO.FocItemDTO foc : listFocItems) {
                if (foc == null) continue;
                Free_Of_Cost_Supplies__c focRec = new Free_Of_Cost_Supplies__c();
                focRec.Quote__c = out.quoteId;
                focRec.Inkarp_FOC__c = foc.inkarpFOC == true;
                focRec.Description__c = foc.description;
                if (foc.inkarpFOC != true && String.isNotBlank(foc.thirdPartyProductName)) {
                    focRec.Product_Name__c = foc.thirdPartyProductName;
                }
                if (foc.inkarpFOC == true) {
                    focRec.Product__c = foc.productId;
                    focRec.Brand__c = mapProdBrandById2.get(foc.productId);
                    Decimal baseLp = mapFocUnitPriceByProd.get(foc.productId);
                    if (foc.focListPrice != null) baseLp = foc.focListPrice;
                    Decimal qty = foc.quantity == null ? 1 : foc.quantity;
                    // Derive unit sales and discount without forcing 100%
                    Decimal unitSales = foc.focUnitSalesPrice;
                    Decimal disc = foc.focDiscount;
                    if (unitSales == null && disc != null && baseLp != null) {
                        unitSales = baseLp * (1 - (disc / 100));
                    } else if (disc == null && unitSales != null && baseLp != null && baseLp > 0) {
                        disc = (1 - (unitSales / baseLp)) * 100;
                    }
                    // If neither provided, default Unit Sales Price to List Price; leave discount null
                    if (unitSales == null) unitSales = baseLp;
                    focRec.Value__c = ((unitSales != null) ? unitSales : (baseLp != null ? baseLp : 0)) * qty;
                    try { focRec.put('FOC_List_Price__c', baseLp); } catch (Exception ignoreLP1) {}
                    try { focRec.put('FOC_Discount__c', disc); } catch (Exception ignoreDP1) {}
                } else {
                    focRec.Brand__c = foc.brand;
                    focRec.Value__c = foc.valueInclGst == null ? 0 : foc.valueInclGst;
                    try { focRec.put('FOC_List_Price__c', null); } catch (Exception ignoreLP2) {}
                    try { focRec.put('FOC_Discount__c', null); } catch (Exception ignoreDP2) {}
                }
                focRec.Quantity__c = foc.quantity == null ? 1 : foc.quantity;
                focRec.Include_FOC_Item_in_Quote__c = foc.includeInQuote != false;
                focToInsert.add(focRec);
            }
            if (!focToInsert.isEmpty()) {
                // ── ATOMIC: throw if any FOC record fails ─────────────────
                try {
                    insert focToInsert;
                } catch (DmlException ex) {
                    List<String> errs = new List<String>();
                    for (Integer i = 0; i < ex.getNumDml(); i++) {
                        errs.add('FOC row ' + (i + 1) + ': ' + ex.getDmlMessage(i));
                    }
                    throw new AuraHandledException('Failed to save Free Of Cost items:\n' + String.join(errs, '\n'));
                }
                for (Integer i = 0; i < focToInsert.size(); i++) {
                    out.focRecordIds.add(focToInsert[i].Id);
                    QuoteProductDTO.FocItemDTO foc = listFocItems[i];
                    if (String.isNotBlank(foc.fileBase64) && String.isNotBlank(foc.fileName)) {
                        ContentVersion cv = new ContentVersion();
                        cv.Title = foc.fileName;
                        cv.PathOnClient = foc.fileName;
                        cv.VersionData = EncodingUtil.base64Decode(foc.fileBase64);
                        cv.IsMajorVersion = true;
                        insert cv;
                        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id LIMIT 1].ContentDocumentId;
                        insert new ContentDocumentLink(
                            ContentDocumentId = docId,
                            LinkedEntityId = focToInsert[i].Id,
                            ShareType = 'V',
                            Visibility = 'AllUsers'
                        );
                    }
                }
            }
        }

        // ── Build PBE maps ────────────────────────────────────────────────
        Set<Id> setPbeIds = new Set<Id>(); Set<String> setProdCodes = new Set<String>(); Set<String> setProdNames = new Set<String>();
        for (QuoteProductDTO.SelectionDTO sel : listSelections) {
            if (sel == null) continue;
            if (sel.pricebookEntryId != null) setPbeIds.add(sel.pricebookEntryId);
            else { if (String.isNotBlank(sel.productCode)) setProdCodes.add(sel.productCode); if (String.isNotBlank(sel.productName)) setProdNames.add(sel.productName); }
        }
        Map<Id, PricebookEntry> mapPbe = setPbeIds.isEmpty() ? new Map<Id, PricebookEntry>() : new Map<Id, PricebookEntry>(PricebookEntrySelector.getByIds(setPbeIds));
        Map<String, PricebookEntry> mapPbeByCode = new Map<String, PricebookEntry>();
        if (!setProdCodes.isEmpty()) {
            for (PricebookEntry p : [SELECT Id, UnitPrice, CurrencyIsoCode, Product2.Id, Product2.Name, Product2.ProductCode FROM PricebookEntry WHERE Pricebook2Id = :idPricebook AND IsActive = true AND Product2.ProductCode IN :setProdCodes AND CurrencyIsoCode = :oppCurrency]) {
                if (p.Product2 != null && String.isNotBlank(p.Product2.ProductCode) && !mapPbeByCode.containsKey(p.Product2.ProductCode)) mapPbeByCode.put(p.Product2.ProductCode, p);
            }
        }
        Map<Id, PricebookEntry> mapPbeByProd = new Map<Id, PricebookEntry>();
        if (!mapPbe.isEmpty()) {
            Set<Id> setProd2Ids = new Set<Id>();
            for (PricebookEntry pbe : mapPbe.values()) { if (pbe.Product2Id != null) setProd2Ids.add(pbe.Product2Id); }
            if (!setProd2Ids.isEmpty()) {
                for (PricebookEntry p : [SELECT Id, UnitPrice, CurrencyIsoCode, Product2Id FROM PricebookEntry WHERE Pricebook2Id = :idPricebook AND IsActive = true AND Product2Id IN :setProd2Ids AND CurrencyIsoCode = :oppCurrency]) mapPbeByProd.put(p.Product2Id, p);
            }
        }
        Map<String, PricebookEntry> mapPbeByName = new Map<String, PricebookEntry>();
        if (!setProdNames.isEmpty()) {
            for (PricebookEntry p : [SELECT Id, UnitPrice, CurrencyIsoCode, Product2.Id, Product2.Name, Product2.ProductCode FROM PricebookEntry WHERE Pricebook2Id = :idPricebook AND IsActive = true AND Product2.Name IN :setProdNames AND CurrencyIsoCode = :oppCurrency]) {
                if (p.Product2 != null && String.isNotBlank(p.Product2.Name) && !mapPbeByName.containsKey(p.Product2.Name)) mapPbeByName.put(p.Product2.Name, p);
            }
        }

        // ── Build GST map ─────────────────────────────────────────────────
        Set<Id> setAllProd2Ids = new Set<Id>();
        for (PricebookEntry p : mapPbe.values()) { if (p.Product2Id != null) setAllProd2Ids.add(p.Product2Id); }
        for (PricebookEntry p : mapPbeByProd.values()) { if (p.Product2Id != null) setAllProd2Ids.add(p.Product2Id); }
        for (PricebookEntry p : mapPbeByCode.values()) { if (p.Product2 != null && p.Product2.Id != null) setAllProd2Ids.add(p.Product2.Id); }
        for (PricebookEntry p : mapPbeByName.values()) { if (p.Product2 != null && p.Product2.Id != null) setAllProd2Ids.add(p.Product2.Id); }
        Map<Id, Decimal> mapGstByProd = new Map<Id, Decimal>();
        if (!setAllProd2Ids.isEmpty()) {
            for (Product2 p2 : [SELECT Id, GST__c FROM Product2 WHERE Id IN :setAllProd2Ids]) {
                try { mapGstByProd.put(p2.Id, (Decimal)p2.get('GST__c')); } catch (Exception ignore) {}
            }
        }

        // ── Build OLIs and QLIs ───────────────────────────────────────────
        List<OpportunityLineItem> listOli = new List<OpportunityLineItem>();
        List<QuoteLineItem> listQli = new List<QuoteLineItem>();
        for (QuoteProductDTO.SelectionDTO sel : (hasSelections ? listSelections : new List<QuoteProductDTO.SelectionDTO>())) {
            if (sel == null) continue;
            Id effPbeId = sel.pricebookEntryId; PricebookEntry pbe = null;
            if (effPbeId != null) { pbe = mapPbe.get(effPbeId); }
            else if (String.isNotBlank(sel.productCode)) { PricebookEntry pFromCode = mapPbeByCode.get(sel.productCode); if (pFromCode != null) { effPbeId = pFromCode.Id; pbe = pFromCode; } }
            if (effPbeId == null && String.isNotBlank(sel.productName)) { PricebookEntry pFromName = mapPbeByName.get(sel.productName); if (pFromName != null) { effPbeId = pFromName.Id; pbe = pFromName; } }
            if (effPbeId == null) continue;
            if (pbe != null && pbe.CurrencyIsoCode != null && oppCurrency != null && pbe.CurrencyIsoCode != oppCurrency) {
                PricebookEntry altPbe = (pbe.Product2Id != null) ? mapPbeByProd.get(pbe.Product2Id) : null;
                if (altPbe != null) { effPbeId = altPbe.Id; pbe = altPbe; }
                else { out.message = (out.message == null ? '' : out.message + '\n') + 'No PBE found in currency ' + oppCurrency + ' for product ' + (pbe.Product2Id != null ? pbe.Product2Id : effPbeId) + '. Skipping.'; continue; }
            }
            Decimal decQty = (sel.quantity == null || sel.quantity <= 0) ? 1 : sel.quantity;
            Decimal baseUnit = (sel.unitPriceOverride != null) ? sel.unitPriceOverride : (pbe != null ? pbe.UnitPrice : null);
            if (baseUnit == null) baseUnit = 0;
            Decimal finalUnit = (sel.isFOC == true) ? 0 : baseUnit;
            List<String> tags = new List<String>();
            if (sel.isFOC == true) tags.add('[FOC]'); if (sel.isOptional == true) tags.add('[Optional]');

            OpportunityLineItem oli = new OpportunityLineItem();
            oli.OpportunityId = opp.Id; oli.PricebookEntryId = effPbeId; oli.Quantity = decQty; oli.UnitPrice = finalUnit; oli.Discount = sel.discount;
            if (!tags.isEmpty()) { String prodName = (pbe != null && pbe.Product2 != null) ? pbe.Product2.Name : null; oli.Description = String.join(tags, ' ') + (String.isNotBlank(prodName) ? ' ' + prodName : ''); }
            listOli.add(oli);

            QuoteLineItem qli = new QuoteLineItem();
            qli.QuoteId = out.quoteId; qli.PricebookEntryId = effPbeId; qli.Quantity = decQty; qli.UnitPrice = finalUnit; qli.Discount = sel.discount;
            if (isCustomLP == true) { try { if (sel.listPriceEdited == true && sel.listPrice != null) qli.put('List_Price__c', sel.listPrice); } catch (Exception e) {} }
            try {
                Decimal gstPct = (pbe != null) ? mapGstByProd.get(pbe.Product2Id) : null;
                Decimal discountFactor = (sel.discount == null) ? 1 : (1 - (sel.discount / 100));
                Decimal gstAmt = (gstPct == null) ? null : ((finalUnit * decQty * discountFactor) * (gstPct / 100));
                qli.put('GST__c', gstPct);
                qli.put('GST_Amount__c', gstAmt);
            } catch (Exception ignoreGst) {}
            if (!tags.isEmpty()) { String prodName2 = (pbe != null && pbe.Product2 != null) ? pbe.Product2.Name : null; qli.Description = String.join(tags, ' ') + (String.isNotBlank(prodName2) ? ' ' + prodName2 : ''); }
            listQli.add(qli);
        }

        out.builtQuoteLineCount = listQli.size();
        out.builtOpportunityLineCount = listOli.size();

        // ── ATOMIC QLI insert ─────────────────────────────────────────────
        if (!listQli.isEmpty()) {
            SObjectAccessDecision decQli = Security.stripInaccessible(AccessType.CREATABLE, listQli);
            List<QuoteLineItem> safeQli = (List<QuoteLineItem>) decQli.getRecords();
            if (safeQli.isEmpty()) throw new SecurityException('Unable to create Quote Line Items due to field-level security.');

            try {
                insert safeQli;
            } catch (DmlException ex) {
                List<String> errs = new List<String>();
                for (Integer i = 0; i < ex.getNumDml(); i++) {
                    errs.add('Product row ' + (i + 1) + ': ' + ex.getDmlMessage(i));
                }
                throw new AuraHandledException('Failed to save Quote Line Items:\n' + String.join(errs, '\n'));
            }

            Set<Id> setInsertedQliIds = new Set<Id>();
            for (QuoteLineItem ql : safeQli) {
                out.quoteLineItemIds.add(ql.Id);
                setInsertedQliIds.add(ql.Id);
            }

            // ── GST backfill ──────────────────────────────────────────────
            if (!setInsertedQliIds.isEmpty()) {
                List<QuoteLineItem> listGstUpdate = new List<QuoteLineItem>();
                for (QuoteLineItem ql : [
                    SELECT Id, Quantity, UnitPrice, Discount, TotalPrice, PricebookEntry.Product2.GST__c
                    FROM QuoteLineItem
                    WHERE Id IN :setInsertedQliIds
                ]) {
                    Decimal gstPct = null;
                    try { gstPct = (Decimal) ql.PricebookEntry.Product2.get('GST__c'); } catch (Exception ignore) {}
                    Decimal qty = (ql.Quantity == null) ? 0 : ql.Quantity;
                    Decimal unit = (ql.UnitPrice == null) ? 0 : ql.UnitPrice;
                    if (gstPct == null) continue;
                    Decimal totalPrice = (ql.TotalPrice == null) ? 0 : ql.TotalPrice;
                    Decimal gstAmt = totalPrice * (gstPct / 100);
                    QuoteLineItem stub = new QuoteLineItem(Id = ql.Id);
                    try { stub.put('GST__c', gstPct); } catch (Exception ignore1) {}
                    try { stub.put('GST_Amount__c', gstAmt); } catch (Exception ignore2) {}
                    listGstUpdate.add(stub);
                }
                if (!listGstUpdate.isEmpty()) {
                    SObjectAccessDecision decUpd = Security.stripInaccessible(AccessType.UPDATABLE, listGstUpdate);
                    List<QuoteLineItem> safeUpd = (List<QuoteLineItem>) decUpd.getRecords();
                    if (!safeUpd.isEmpty()) {
                        try {
                            update safeUpd;
                        } catch (DmlException ex) {
                            List<String> errs = new List<String>();
                            for (Integer i = 0; i < ex.getNumDml(); i++) {
                                errs.add('GST row ' + (i + 1) + ': ' + ex.getDmlMessage(i));
                            }
                            throw new AuraHandledException('Failed to update GST on Quote Line Items:\n' + String.join(errs, '\n'));
                        }
                    }
                }
            }

        } else {
            out.message = (out.message == null ? '' : out.message + '\n') + 'No Quote Line Items were built from provided selections.';
        }

        // ── ATOMIC OLI insert ─────────────────────────────────────────────
        if (!listOli.isEmpty()) {
            try {
                insert listOli;
            } catch (DmlException ex) {
                List<String> errs = new List<String>();
                for (Integer i = 0; i < ex.getNumDml(); i++) {
                    errs.add('Product row ' + (i + 1) + ': ' + ex.getDmlMessage(i));
                }
                throw new AuraHandledException('Failed to save Opportunity Line Items:\n' + String.join(errs, '\n'));
            }
            for (OpportunityLineItem o : listOli) out.opportunityLineItemIds.add(o.Id);
        } else {
            out.message = (out.message == null ? '' : out.message + '\n') + 'No Opportunity Line Items were built from provided selections.';
        }

        Integer qliCreated = (out.quoteLineItemIds == null) ? 0 : out.quoteLineItemIds.size();
        Integer oliCreated = (out.opportunityLineItemIds == null) ? 0 : out.opportunityLineItemIds.size();
        Integer focCreated = (out.focRecordIds == null) ? 0 : out.focRecordIds.size();
        if (qliCreated == 0 && oliCreated == 0 && focCreated == 0) {
            String base = 'No line items were created. Selections received: ' + (out.receivedSelectionCount == null ? 0 : out.receivedSelectionCount) + ', built QLI: ' + (out.builtQuoteLineCount == null ? 0 : out.builtQuoteLineCount) + ', built OLI: ' + (out.builtOpportunityLineCount == null ? 0 : out.builtOpportunityLineCount) + '.';
            out.message = base + (String.isBlank(out.message) ? '' : ' Details: ' + out.message);
        }
        return out;
    }

    // ── Fetch the primary OpportunityContactRole for an Opportunity ───────
    // Returns a small wrapper with contactId + email, or nulls if none found.
    private static Map<String, Object> getPrimaryContactInfo(Id idOpportunity) {
        Map<String, Object> info = new Map<String, Object>{ 'contactId' => null, 'email' => null };
        if (idOpportunity == null) return info;
        List<OpportunityContactRole> roles = [
            SELECT ContactId, Contact.Email
            FROM OpportunityContactRole
            WHERE OpportunityId = :idOpportunity
              AND IsPrimary = true
            LIMIT 1
        ];
        if (!roles.isEmpty()) {
            info.put('contactId', roles[0].ContactId);
            info.put('email', roles[0].Contact != null ? roles[0].Contact.Email : null);
        }
        return info;
    }

    // Helper: parse decimal strings (strip commas) safely
    private static Decimal parseDecimal(String s) {
        if (String.isBlank(s)) return null;
        String t = s.replace(',', '').trim();
        try { return Decimal.valueOf(t); } catch (Exception ex) { return null; }
    }

    private static QuoteProductDTO.UpsertResult upsertAllEdit(
        Id idQuote, Opportunity opp, Id idPricebook,
        List<QuoteProductDTO.SelectionDTO> listSelections, Boolean isCustomLP,
        List<QuoteProductDTO.FocItemDTO> listFocItems, List<QuoteProductDTO.OptionalItemDTO> listOptionalItems,
        String strPaymentTerms, String strQuotationType, String strIqOq, String strPq,
        String strPoNumber, String strPoValue, String strQuoteFileName, String strQuoteFileBase64, String strDeliveryTerms,
        String strWarrantyTerms,
        String strAmc,
        String strQuoteSubject,
        ExtraQuoteOptions extras
    ) {
        QuoteProductDTO.UpsertResult out = new QuoteProductDTO.UpsertResult();
        out.quoteLineItemIds = new List<Id>(); out.opportunityLineItemIds = new List<Id>(); out.focRecordIds = new List<Id>();
        out.quoteId = idQuote; out.receivedSelectionCount = listSelections == null ? 0 : listSelections.size();

        // ── 1. Update Quote fields ────────────────────────────────────────
        Quote q = new Quote(Id = idQuote);
        q.Pricebook2Id = idPricebook;
        try { q.put('Custom_LP_On_Quote__c', isCustomLP == true ? 'Yes' : 'No'); } catch(Exception e) {}
        try { if (String.isNotBlank(strPaymentTerms)) q.put('New_Payment_Terms__c', strPaymentTerms); } catch(Exception e) {}
        try { if (String.isNotBlank(strQuotationType)) q.put('Quotation_Type__c', strQuotationType); } catch(Exception e) {}
        try { if (extras != null && String.isNotBlank(extras.quotationTerms)) q.put('Quotation_Terms__c', extras.quotationTerms); } catch(Exception e) {}
        try { if (String.isNotBlank(strIqOq)) q.put('IQ_OQ__c', strIqOq); } catch(Exception e) {}
        try { if (String.isNotBlank(strPq)) q.put('PQ__c', strPq); } catch(Exception e) {}
        try { q.put('Po_Number__c', strPoNumber); } catch(Exception e) {}
        try { q.put('Po_Value__c', parseDecimal(strPoValue)); } catch(Exception e) {}
        try {
            q.put('PO_Date__c', (extras != null) ? extras.poDate : null);
        } catch(Exception e) {}
        try { if (String.isNotBlank(strDeliveryTerms)) q.put('Delivery_Terms__c', strDeliveryTerms); } catch(Exception e) {}
        try { if (String.isNotBlank(strWarrantyTerms)) q.put('Warranty_Terms__c', strWarrantyTerms); } catch(Exception e) {}
        try { if (String.isNotBlank(strQuoteSubject)) q.put('Quote_Subject__c', strQuoteSubject); } catch(Exception e) {}
        // New UI fields on edit (via extras)
        try { if (extras != null && String.isNotBlank(extras.additionalAmcAfterWarranty)) q.put('Additional_AMC_After_Warranty_Period__c', extras.additionalAmcAfterWarranty); } catch(Exception e) {}
        try { if (extras != null && String.isNotBlank(extras.transportationCharges)) q.put('Transportation_Charges__c', extras.transportationCharges); } catch(Exception e) {}
        try { if (extras != null && String.isNotBlank(extras.additionalWarrantyTerms)) q.put('Additional_Warranty_Terms__c', extras.additionalWarrantyTerms); } catch(Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_IQ_OQ__c', extras.includeIqoq == true); } catch(Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_PQ__c', extras.includePq == true); } catch(Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_AMC__c', extras.includeAmc == true); } catch(Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_Transportation_Charges__c', extras.includeTransportation == true); } catch(Exception e) {}
        try { if (extras != null) q.put('Include_in_Quote_Additional_Warranty__c', extras.includeAdditionalWarranty == true); } catch(Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterIqoqValue)) {
                Decimal d = parseDecimal(extras.enterIqoqValue);
                if (d != null) q.put('Enter_ValueIQOQ__c', d);
            }
        } catch(Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterPqValue)) {
                Decimal d = parseDecimal(extras.enterPqValue);
                if (d != null) q.put('Enter_ValuePQ__c', d);
            }
        } catch(Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterAmcValue2)) {
                Decimal d = parseDecimal(extras.enterAmcValue2);
                if (d != null) q.put('Enter_ValueAMC__c', d);
            }
        } catch(Exception e) {}
        // Persist AMC__c directly from Enter No of Months (Number field)
        try {
            if (extras != null) {
                Decimal decAmcMonths = parseDecimal(extras.enterAmcNoOfMonths);
                q.put('AMC__c', decAmcMonths);
            }
        } catch(Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.transportationChargesValue)) {
                Decimal d = parseDecimal(extras.transportationChargesValue);
                if (d != null) q.put('Transportation_Charges_Value__c', d);
            }
        } catch(Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.additionalWarrantyTermsValue)) {
                Decimal d = parseDecimal(extras.additionalWarrantyTermsValue);
                if (d != null) q.put('Additional_Warranty_Terms_Value__c', d);
            }
        } catch(Exception e) {}
        try {
            if (extras != null && String.isNotBlank(extras.enterNoOfYears)) {
                Decimal d = parseDecimal(extras.enterNoOfYears);
                if (d != null) q.put('Enter_No_of_Years__c', d);
            }
        } catch(Exception e) {}
        try {
            String strResolvedPlaceOfSupply = (extras != null && String.isNotBlank(extras.placeOfSupply))
                ? extras.placeOfSupply
                : ('FC'.equalsIgnoreCase(strQuotationType) ? 'Direct Supply' : opp.Place_of_Supply__c);
            q.put('Place_of_Supply__c', strResolvedPlaceOfSupply);
        } catch (Exception e) {}
        // ── Map primary Opportunity Contact Role → Quote ContactId + Email ─
        try {
            Map<String, Object> contactInfo = getPrimaryContactInfo(opp.Id);
            if (contactInfo.get('contactId') != null) q.put('ContactId', (Id) contactInfo.get('contactId'));
            if (contactInfo.get('email') != null) q.put('Email', (String) contactInfo.get('email'));
        } catch (Exception e) {}

        // ── 2. Optional JSON ──────────────────────────────────────────────
        try {
            if (listOptionalItems != null && !listOptionalItems.isEmpty()) {
                List<Map<String,Object>> op = new List<Map<String,Object>>();
                for (QuoteProductDTO.OptionalItemDTO opt : listOptionalItems) {
                    if (opt == null) continue;
                    Map<String,Object> m = new Map<String,Object>();
                    m.put('productName', opt.productName);
                    m.put('productCode', opt.productCode);
                    m.put('quantity', opt.quantity);
                    m.put('unitPrice', opt.unitPrice);
                    m.put('pricebookEntryId', opt.pricebookEntryId);
                    m.put('includeInQuote', opt.includeInQuote != false);
                    op.add(m);
                }
                q.put('Optional_Products__c', JSON.serialize(op));
            } else { q.put('Optional_Products__c', null); }
        } catch(Exception e) {}

        // A file is being uploaded → mark PO file status on the same update DML
        if (String.isNotBlank(strQuoteFileBase64) && String.isNotBlank(strQuoteFileName)) {
            try { q.put('PO_File__c', true); } catch (Exception ignorePoFlagEdit) {}
        }

        update q;

        // ── 3. Quote file upload ──────────────────────────────────────────
        if (String.isNotBlank(strQuoteFileBase64) && String.isNotBlank(strQuoteFileName)) {
            try {
                ContentVersion cv = new ContentVersion();
                cv.Title = strQuoteFileName; cv.PathOnClient = strQuoteFileName;
                cv.VersionData = EncodingUtil.base64Decode(strQuoteFileBase64);
                cv.FirstPublishLocationId = idQuote;
                insert cv;
            } catch (Exception e) { System.debug('Quote file upload failed in edit: ' + e.getMessage()); }
        }

        // ── 4. Delete existing FOC records and re-insert ──────────────────
        try {
            List<Free_Of_Cost_Supplies__c> existingFoc = [SELECT Id FROM Free_Of_Cost_Supplies__c WHERE Quote__c = :idQuote];
            if (!existingFoc.isEmpty()) delete existingFoc;
        } catch (Exception e) { System.debug('Failed to delete existing FOC records: ' + e.getMessage()); }

        if (listFocItems != null && !listFocItems.isEmpty()) {
            Map<Id, String> mapProdBrandById = new Map<Id, String>(); Map<Id, Decimal> mapFocUnitPrice = new Map<Id, Decimal>();
            Set<Id> setInkarpProdIds = new Set<Id>(); String oppCurrency = opp.CurrencyIsoCode;
            for (QuoteProductDTO.FocItemDTO ftmp : listFocItems) { if (ftmp != null && ftmp.inkarpFOC == true && ftmp.productId != null) setInkarpProdIds.add(ftmp.productId); }
            if (!setInkarpProdIds.isEmpty()) {
                for (Product2 p2 : [SELECT Id, Name, Vendor_Principal__c, Vendor_Principal__r.Name FROM Product2 WHERE Id IN :setInkarpProdIds]) {
                    String vn = (p2.Vendor_Principal__r != null) ? p2.Vendor_Principal__r.Name : null;
                    mapProdBrandById.put(p2.Id, String.isNotBlank(vn) ? vn : p2.Name);
                }
                for (PricebookEntry pb : [SELECT Product2Id, UnitPrice FROM PricebookEntry WHERE Pricebook2Id = :idPricebook AND IsActive = true AND Product2Id IN :setInkarpProdIds AND CurrencyIsoCode = :oppCurrency]) {
                    if (!mapFocUnitPrice.containsKey(pb.Product2Id)) mapFocUnitPrice.put(pb.Product2Id, pb.UnitPrice);
                }
            }
            List<Free_Of_Cost_Supplies__c> focToInsert = new List<Free_Of_Cost_Supplies__c>();
            for (QuoteProductDTO.FocItemDTO foc : listFocItems) {
                if (foc == null) continue;
                Free_Of_Cost_Supplies__c focRec = new Free_Of_Cost_Supplies__c();
                focRec.Quote__c = idQuote; focRec.Inkarp_FOC__c = foc.inkarpFOC == true;
                focRec.Description__c = foc.description;
                if (foc.inkarpFOC != true && String.isNotBlank(foc.thirdPartyProductName)) {
                    focRec.Product_Name__c = foc.thirdPartyProductName;
                }
                if (foc.inkarpFOC == true) {
                    focRec.Product__c = foc.productId; focRec.Brand__c = mapProdBrandById.get(foc.productId);
                    Decimal baseLp = mapFocUnitPrice.get(foc.productId);
                    if (foc.focListPrice != null) baseLp = foc.focListPrice;
                    Decimal qty = foc.quantity == null ? 1 : foc.quantity;
                    Decimal unitSales = foc.focUnitSalesPrice;
                    Decimal disc = foc.focDiscount;
                    if (unitSales == null && disc != null && baseLp != null) {
                        unitSales = baseLp * (1 - (disc / 100));
                    } else if (disc == null && unitSales != null && baseLp != null && baseLp > 0) {
                        disc = (1 - (unitSales / baseLp)) * 100;
                    }
                    // Do not force 100% discount. If neither provided, default Unit Sales Price to List Price; leave discount null
                    if (unitSales == null) unitSales = baseLp;
                    focRec.Value__c = ((unitSales != null) ? unitSales : (baseLp != null ? baseLp : 0)) * qty;
                    try { focRec.put('FOC_List_Price__c', baseLp); } catch (Exception ignoreLP3) {}
                    try { focRec.put('FOC_Discount__c', disc); } catch (Exception ignoreDP3) {}
                } else {
                    focRec.Brand__c = foc.brand; focRec.Value__c = foc.valueInclGst == null ? 0 : foc.valueInclGst;
                    try { focRec.put('FOC_List_Price__c', null); } catch (Exception ignoreLP4) {}
                    try { focRec.put('FOC_Discount__c', null); } catch (Exception ignoreDP4) {}
                }
                focRec.Quantity__c = foc.quantity == null ? 1 : foc.quantity;
                focRec.Include_FOC_Item_in_Quote__c = foc.includeInQuote != false;
                focToInsert.add(focRec);
            }
            if (!focToInsert.isEmpty()) {
                // ── ATOMIC: throw if any FOC record fails ─────────────────
                try {
                    insert focToInsert;
                } catch (DmlException ex) {
                    List<String> errs = new List<String>();
                    for (Integer i = 0; i < ex.getNumDml(); i++) {
                        errs.add('FOC row ' + (i + 1) + ': ' + ex.getDmlMessage(i));
                    }
                    throw new AuraHandledException('Failed to save Free Of Cost items:\n' + String.join(errs, '\n'));
                }
                for (Integer i = 0; i < focToInsert.size(); i++) {
                    out.focRecordIds.add(focToInsert[i].Id);
                    QuoteProductDTO.FocItemDTO foc = listFocItems[i];
                    if (String.isNotBlank(foc.fileBase64) && String.isNotBlank(foc.fileName)) {
                        ContentVersion cv = new ContentVersion();
                        cv.Title = foc.fileName;
                        cv.PathOnClient = foc.fileName;
                        cv.VersionData = EncodingUtil.base64Decode(foc.fileBase64);
                        cv.IsMajorVersion = true;
                        insert cv;
                        Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id LIMIT 1].ContentDocumentId;
                        insert new ContentDocumentLink(
                            ContentDocumentId = docId,
                            LinkedEntityId = focToInsert[i].Id,
                            ShareType = 'V',
                            Visibility = 'AllUsers'
                        );
                    }
                }
            }
        }

        // ── 5. Load existing QLIs ─────────────────────────────────────────
        Map<Id, QuoteLineItem> mapExistingQliByPbe = new Map<Id, QuoteLineItem>();
        for (QuoteLineItem qli : [SELECT Id, PricebookEntryId, Quantity, UnitPrice, Discount FROM QuoteLineItem WHERE QuoteId = :idQuote]) mapExistingQliByPbe.put(qli.PricebookEntryId, qli);

        // ── 6. Build PBE pricing map ──────────────────────────────────────
        Set<Id> setPbeIds = new Set<Id>();
        for (QuoteProductDTO.SelectionDTO sel : listSelections) { if (sel != null && sel.pricebookEntryId != null) setPbeIds.add(sel.pricebookEntryId); }
        Map<Id, PricebookEntry> mapPbe = setPbeIds.isEmpty() ? new Map<Id, PricebookEntry>() : new Map<Id, PricebookEntry>(PricebookEntrySelector.getByIds(setPbeIds));

        // ── GST map for edit flow ─────────────────────────────────────────
        Set<Id> setProdIdsForEdit = new Set<Id>();
        for (PricebookEntry p : mapPbe.values()) { if (p.Product2Id != null) setProdIdsForEdit.add(p.Product2Id); }
        Map<Id, Decimal> mapGstByProd = new Map<Id, Decimal>();
        if (!setProdIdsForEdit.isEmpty()) {
            for (Product2 p2 : [SELECT Id, GST__c FROM Product2 WHERE Id IN :setProdIdsForEdit]) {
                try { mapGstByProd.put(p2.Id, (Decimal)p2.get('GST__c')); } catch (Exception ignore) {}
            }
        }

        // ── 7. Categorize into update / insert ────────────────────────────
        List<QuoteLineItem> qliToUpdate = new List<QuoteLineItem>(); List<QuoteLineItem> qliToInsert = new List<QuoteLineItem>(); Set<Id> pbeIdsInNewSelections = new Set<Id>();
        for (QuoteProductDTO.SelectionDTO sel : listSelections) {
            if (sel == null || sel.pricebookEntryId == null) continue;
            pbeIdsInNewSelections.add(sel.pricebookEntryId);
            PricebookEntry pbe = mapPbe.get(sel.pricebookEntryId);
            Decimal decQty = (sel.quantity == null || sel.quantity <= 0) ? 1 : sel.quantity;
            Decimal baseUnit = (sel.unitPriceOverride != null) ? sel.unitPriceOverride : (pbe != null ? pbe.UnitPrice : 0);
            Decimal finalUnit = (sel.isFOC == true) ? 0 : baseUnit;
            if (mapExistingQliByPbe.containsKey(sel.pricebookEntryId)) {
                QuoteLineItem qli = new QuoteLineItem(Id = mapExistingQliByPbe.get(sel.pricebookEntryId).Id);
                qli.Quantity = decQty; qli.UnitPrice = finalUnit; qli.Discount = sel.discount;
                try { if (isCustomLP == true && sel.listPriceEdited == true && sel.listPrice != null) { qli.put('List_Price__c', sel.listPrice); } else { qli.put('List_Price__c', null); } } catch(Exception e) {}
                try {
                    Decimal gstPct = (pbe != null) ? mapGstByProd.get(pbe.Product2Id) : null;
                    Decimal discountFactor = (sel.discount == null) ? 1 : (1 - (sel.discount / 100));
                    Decimal gstAmt = (gstPct == null) ? null : ((finalUnit * decQty * discountFactor) * (gstPct / 100));
                    qli.put('GST__c', gstPct);
                    qli.put('GST_Amount__c', gstAmt);
                } catch (Exception ignoreGst) {}
                qliToUpdate.add(qli);
            } else {
                QuoteLineItem qli = new QuoteLineItem();
                qli.QuoteId = idQuote; qli.PricebookEntryId = sel.pricebookEntryId; qli.Quantity = decQty; qli.UnitPrice = finalUnit; qli.Discount = sel.discount;
                // Set Product2Id explicitly so the before-save flow can resolve
                // $Record.Product2.GST__c (it's null during before-save otherwise).
                try { if (pbe != null && pbe.Product2Id != null) qli.Product2Id = pbe.Product2Id; } catch (Exception e) {}
                try { if (isCustomLP == true && sel.listPriceEdited == true && sel.listPrice != null) qli.put('List_Price__c', sel.listPrice); } catch(Exception e) {}
                try {
                    Decimal gstPct = (pbe != null) ? mapGstByProd.get(pbe.Product2Id) : null;
                    Decimal discountFactor = (sel.discount == null) ? 1 : (1 - (sel.discount / 100));
                    Decimal gstAmt = (gstPct == null) ? null : ((finalUnit * decQty * discountFactor) * (gstPct / 100));
                    qli.put('GST__c', gstPct);
                    qli.put('GST_Amount__c', gstAmt);
                } catch (Exception ignoreGst) {}
                qliToInsert.add(qli);
            }
        }

        // ── 8. Delete removed QLIs ────────────────────────────────────────
        List<QuoteLineItem> qliToDelete = new List<QuoteLineItem>();
        for (Id pbeId : mapExistingQliByPbe.keySet()) { if (!pbeIdsInNewSelections.contains(pbeId)) qliToDelete.add(new QuoteLineItem(Id = mapExistingQliByPbe.get(pbeId).Id)); }
        if (!qliToDelete.isEmpty()) delete qliToDelete;

        // ── 9. ATOMIC DML: upsert all in one operation so the orchestration
        //    fires only after all QLIs are committed, preventing the mid-
        //    transaction lock that broke a subsequent insert.
        List<QuoteLineItem> allQli = new List<QuoteLineItem>();
        allQli.addAll(qliToUpdate);
        allQli.addAll(qliToInsert);
        if (!allQli.isEmpty()) {
            try {
                upsert allQli;
            } catch (DmlException ex) {
                List<String> errs = new List<String>();
                for (Integer i = 0; i < ex.getNumDml(); i++) {
                    errs.add('Product row ' + (i + 1) + ': ' + ex.getDmlMessage(i));
                }
                throw new AuraHandledException('Failed to save Quote Line Items:\n' + String.join(errs, '\n'));
            }
            for (QuoteLineItem ql : allQli) out.quoteLineItemIds.add(ql.Id);
        }

        out.builtQuoteLineCount = qliToUpdate.size() + qliToInsert.size();
        return out;
    }
}