public without sharing class QuoteProductController {

    @AuraEnabled(cacheable=true)
    public static List<Pricebook2> getActivePricebooks() {
        try {
            return OpportunityQuoteProductService.getActivePricebooks();
        } catch (Exception e) {
            throw new AuraHandledException('Failed to load Price Books: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static Map<String, Object> getExistingQuoteData(Id quoteId) {
        try {
            // Fetch Quote fields
            Quote q = [
                SELECT Id, Pricebook2Id, Custom_LP_On_Quote__c,
                       New_Payment_Terms__c, Quote_FOC__c, Optional_Products__c, Quotation_Type__c, Quotation_Terms__c, IQ_OQ__c, PQ__c, Po_Value__c, Po_Number__c, PO_Date__c, Delivery_Terms__c, Warranty_Terms__c,
                       AMC__c, Enter_ValueAMC__c, Quote_Subject__c, Additional_AMC_After_Warranty_Period__c,
                       Additional_Warranty_Terms__c, Additional_Warranty_Terms_Value__c, Enter_No_of_Years__c, Place_of_Supply__c,
                       Transportation_Charges__c, Transportation_Charges_Value__c, Sales_In_Charge__c
                FROM Quote
                WHERE Id = :quoteId
                LIMIT 1
            ];

            // Fetch existing QLIs
            List<QuoteLineItem> qlis = [
                SELECT Id, PricebookEntryId, Quantity, UnitPrice, ListPrice,
                       List_Price__c, Discount, Approval_Comments__c, Max_Discount_Allowed__c,
                       PricebookEntry.Pricebook2Id,
                       PricebookEntry.Product2.Name,
                       PricebookEntry.Product2.ProductCode,
                       PricebookEntry.Product2.Vendor_Principal__r.Name
                FROM QuoteLineItem
                WHERE QuoteId = :quoteId
            ];

            List<Free_Of_Cost_Supplies__c> focRecords = [
                SELECT Id, Product__c, Product__r.Name, Product__r.ProductCode, Brand__c, Description__c,
                       Quantity__c, Value__c, Inkarp_FOC__c, Include_FOC_Item_in_Quote__c, Product_Name__c,
                       FOC_List_Price__c, FOC_Discount__c
                FROM Free_Of_Cost_Supplies__c
                WHERE Quote__c = :quoteId
            ];

            List<Map<String, Object>> focItems = new List<Map<String, Object>>();
            for (Free_Of_Cost_Supplies__c foc : focRecords) {
                Map<String, Object> m = new Map<String, Object>();
                m.put('existingFocId', foc.Id);
                m.put('inkarpFOC', foc.Inkarp_FOC__c);
                m.put('productId', foc.Product__c);
                m.put('brand', foc.Brand__c);
                m.put('description', foc.Description__c);
                m.put('quantity', foc.Quantity__c);
                m.put('valueInclGst', foc.Value__c);
                m.put('includeInQuote', foc.Include_FOC_Item_in_Quote__c);
                m.put('thirdPartyProductName', foc.Product_Name__c);
                // Seed new FOC pricing fields for edit flows
                m.put('focListPrice', foc.FOC_List_Price__c);
                m.put('focDiscount', foc.FOC_Discount__c);
                // Display fields for Inkarp product reference
                try { m.put('productName', foc.Product__r != null ? foc.Product__r.Name : null); } catch (Exception ignorePName) {}
                try { m.put('productCode', foc.Product__r != null ? (String)foc.Product__r.get('ProductCode') : null); } catch (Exception ignorePCode) {}
                // Derive unit sales price when possible for Inkarp items
                if (foc.Inkarp_FOC__c == true && foc.Quantity__c != null && foc.Quantity__c > 0 && foc.Value__c != null) {
                    Decimal usp = foc.Value__c / foc.Quantity__c;
                    m.put('focUnitSalesPrice', usp);
                }
                focItems.add(m);
            }

            List<Map<String, Object>> items = new List<Map<String, Object>>();
            for (QuoteLineItem qli : qlis) {
                Map<String, Object> m = new Map<String, Object>();
                m.put('pricebookEntryId', qli.PricebookEntryId);
                m.put('quantity', qli.Quantity);
                m.put('unitPrice', qli.UnitPrice);
                m.put('listPrice', qli.ListPrice != null ? qli.ListPrice : qli.UnitPrice);
                m.put('customListPrice', qli.List_Price__c);
                m.put('discount', qli.Discount);
                m.put('productName', qli.PricebookEntry?.Product2?.Name);
                m.put('productCode', qli.PricebookEntry?.Product2?.ProductCode);
                m.put('vendorPrincipalName', qli.PricebookEntry?.Product2?.Vendor_Principal__r?.Name);
                m.put('isFOC', false);
                m.put('isOptional', false);
                m.put('approvalComments', qli.Approval_Comments__c);
                m.put('maxDiscountAllowed', qli.Max_Discount_Allowed__c);
                items.add(m);
            }

            Map<String, Object> result = new Map<String, Object>();
            result.put('pricebookId', q.Pricebook2Id);
            Boolean isCustomLP = (q.Custom_LP_On_Quote__c == 'Yes');
            result.put('customLP', isCustomLP);
            result.put('paymentTerms', q.New_Payment_Terms__c);
            result.put('focJson', q.Quote_FOC__c);
            result.put('focItems', focItems);
            result.put('optionalJson', q.Optional_Products__c);
            result.put('items', items);
            result.put('poValue', q.Po_Value__c);
            result.put('poNumber', q.Po_Number__c);
            result.put('poDate', q.PO_Date__c);
            result.put('quotationType', q.Quotation_Type__c);
            result.put('quotationTerms', q.get('Quotation_Terms__c'));
            result.put('iqOq', q.IQ_OQ__c);
            result.put('pq', q.PQ__c);
            result.put('deliveryTerms', q.Delivery_Terms__c);
            result.put('warrantyTerms', q.Warranty_Terms__c);
            result.put('amc', q.AMC__c);
            result.put('additionalAmcAfterWarranty', q.get('Additional_AMC_After_Warranty_Period__c'));
            result.put('additionalWarrantyTerms', q.get('Additional_Warranty_Terms__c'));
            result.put('addlWarrantyTermsValue', q.get('Additional_Warranty_Terms_Value__c'));
            result.put('enterNoOfYears', q.get('Enter_No_of_Years__c'));
            result.put('transportationCharges', q.get('Transportation_Charges__c'));
            result.put('transChargesValue', q.get('Transportation_Charges_Value__c'));
            result.put('placeOfSupply', q.Place_of_Supply__c);
            result.put('quoteSubject', q.Quote_Subject__c);
            result.put('salesInCharge', q.Sales_In_Charge__c);

            String existingFileName = null;
            List<ContentDocumentLink> links = [
                SELECT ContentDocument.Title, ContentDocument.FileExtension,
                       ContentDocument.CreatedDate
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :quoteId
                ORDER BY ContentDocument.CreatedDate DESC
                LIMIT 1
            ];
            if (!links.isEmpty()) {
                ContentDocumentLink l = links[0];
                existingFileName = l.ContentDocument.Title +
                    (String.isNotBlank(l.ContentDocument.FileExtension)
                        ? '.' + l.ContentDocument.FileExtension : '');
            }
            result.put('existingQuoteFileName', existingFileName);
            return result;
        } catch (Exception e) {
            throw new AuraHandledException('Failed to load quote data: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static List<QuoteProductDTO.ProductRowDTO> searchProducts(Id pricebookId, String searchTerm, Integer pageSize, Integer pageNumber, Id opportunityId) {
        try {
            return OpportunityQuoteProductService.searchProducts(pricebookId, searchTerm, pageSize, pageNumber, opportunityId);
        } catch (Exception e) {
            throw new AuraHandledException('Failed to search products: ' + e.getMessage());
        }
    }

    public class FinishV2DTO {
        @AuraEnabled public Id opportunityId;
        @AuraEnabled public Id pricebookId;
        @AuraEnabled public Id quoteId;
        @AuraEnabled public List<QuoteProductDTO.SelectionDTO> selections;
        @AuraEnabled public Boolean customLP;
        @AuraEnabled public List<QuoteProductDTO.FocItemDTO> focItems;
        @AuraEnabled public String paymentTerms;
        @AuraEnabled public String quotationType;
        @AuraEnabled public String iqOq;
        @AuraEnabled public String pq;
    }

    @AuraEnabled(cacheable=true)
    public static List<QuoteProductDTO.ProductRowDTO> getProductsByPbeIds(List<Id> pbeIds) {
        try {
            List<QuoteProductDTO.ProductRowDTO> listRows = new List<QuoteProductDTO.ProductRowDTO>();
            for (PricebookEntry pbe : [
                SELECT Id, UnitPrice, CurrencyIsoCode,
                       Product2.Name, Product2.ProductCode,
                       Product2.Part_Number__c,
                       Product2.Vendor_Name__c,
                       Product2.Product_Category__c,
                       Product2.Product_Sub_Category__c,
                       Product2.Vendor_Principal__c,
                       Product2.Vendor_Principal__r.Name,
                       Product2.Maximum_Discount_Allowed__c
                FROM PricebookEntry
                WHERE Id IN :pbeIds
                  AND IsActive = true
            ]) {
                QuoteProductDTO.ProductRowDTO row = new QuoteProductDTO.ProductRowDTO();
                row.pricebookEntryId = pbe.Id;
                row.productName = pbe.Product2?.Name;
                row.productCode = pbe.Product2?.ProductCode;
                row.unitPrice = pbe.UnitPrice;
                row.currencyIsoCode = pbe.CurrencyIsoCode;
                row.listPrice = pbe.UnitPrice;
                try { row.partNumber = (String)pbe.Product2?.get('Part_Number__c'); } catch(Exception e) {}
                try { row.vendorName = (String)pbe.Product2?.get('Vendor_Name__c'); } catch(Exception e) {}
                try {
                    SObject prodSO = (pbe == null) ? null : pbe.getSObject('Product2');
                    SObject vpSO = (prodSO == null) ? null : prodSO.getSObject('Vendor_Principal__r');
                    row.vendorPrincipalName = (vpSO == null) ? null : (String) vpSO.get('Name');
                } catch (Exception e) {}
                try { row.productCategory = (String)pbe.Product2?.get('Product_Category__c'); } catch(Exception e) {}
                try { row.productSubCategory = (String)pbe.Product2?.get('Product_Sub_Category__c'); } catch(Exception e) {}
                try { row.maximumDiscountAllowed = (Decimal)pbe.Product2?.get('Maximum_Discount_Allowed__c'); } catch(Exception e) {}
                listRows.add(row);
            }
            return listRows;
        } catch(Exception e) {
            throw new AuraHandledException('Failed to load products by PBE IDs: ' + e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getVendorAndListPrice(Id productId, Id pricebookId, Id opportunityId) {
        Map<String, Object> out = new Map<String, Object>();
        try {
            if (productId == null || pricebookId == null) {
                return out;
            }
            String oppCurrency = null;
            if (opportunityId != null) {
                List<Opportunity> opps = [
                    SELECT CurrencyIsoCode
                    FROM Opportunity
                    WHERE Id = :opportunityId
                    LIMIT 1
                ];
                if (!opps.isEmpty()) oppCurrency = opps[0].CurrencyIsoCode;
            }

            Product2 p = [
                SELECT Id, Name, Description, Vendor_Principal__r.Name
                FROM Product2
                WHERE Id = :productId
                LIMIT 1
            ];
            out.put('vendorPrincipalName', p.Vendor_Principal__r != null ? p.Vendor_Principal__r.Name : null);
            out.put('productName', p.Name);
            out.put('description', p.Description);

            PricebookEntry pbe;
            if (oppCurrency != null) {
                List<PricebookEntry> pbes = [
                    SELECT Id, UnitPrice, CurrencyIsoCode
                    FROM PricebookEntry
                    WHERE Pricebook2Id = :pricebookId
                      AND Product2Id   = :productId
                      AND IsActive     = true
                      AND CurrencyIsoCode = :oppCurrency
                    ORDER BY UnitPrice ASC
                    LIMIT 1
                ];
                if (!pbes.isEmpty()) pbe = pbes[0];
            }
            if (pbe == null) {
                List<PricebookEntry> pbesAny = [
                    SELECT Id, UnitPrice, CurrencyIsoCode
                    FROM PricebookEntry
                    WHERE Pricebook2Id = :pricebookId
                      AND Product2Id   = :productId
                      AND IsActive     = true
                    ORDER BY UnitPrice ASC
                    LIMIT 1
                ];
                if (!pbesAny.isEmpty()) pbe = pbesAny[0];
            }
            out.put('unitPrice', pbe != null ? pbe.UnitPrice : null);
            return out;
        } catch (Exception e) {
            throw new AuraHandledException('Failed to resolve vendor/list price: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static QuoteProductDTO.UpsertResult finishV2(String finishV2) {
        try {
            Map<String, Object> mapRoot = (Map<String, Object>) JSON.deserializeUntyped(finishV2);

            Id idOpportunity       = (Id) toId(mapRoot.get('opportunityId'));
            Id idPricebook         = (Id) toId(mapRoot.get('pricebookId'));
            Id idQuote             = (Id) toId(mapRoot.get('quoteId'));
            Boolean isCustomLP     = toBoolean(mapRoot.get('customLP'));
            String strPaymentTerms = toStringVal(mapRoot.get('paymentTerms'));
            String strQuotationType = toStringVal(mapRoot.get('quotationType'));
            String strQuotationTerms = toStringVal(mapRoot.get('quotationTerms'));
            String strIqOq         = toStringVal(mapRoot.get('iqOq'));
            String strPq           = toStringVal(mapRoot.get('pq'));
            String strPoNumber     = toStringVal(mapRoot.get('poNumber'));
            String strPoValue      = toStringVal(mapRoot.get('poValue'));
            Object objPoDate = mapRoot.get('poDate');
            Date dtPoDate = toDateVal(objPoDate);
            String strPoDateRaw = toStringVal(objPoDate);
            String strQuoteFileName   = toStringVal(mapRoot.get('quoteFileName'));
            String strQuoteFileBase64 = toStringVal(mapRoot.get('quoteFileBase64'));
            String strDeliveryTerms  = toStringVal(mapRoot.get('deliveryTerms'));
            String strWarrantyTerms  = toStringVal(mapRoot.get('warrantyTerms'));
            String strAmc            = toStringVal(mapRoot.get('amc'));
            String strQuoteSubject   = toStringVal(mapRoot.get('quoteSubject'));

            // New UI fields
            String strAdditionalAmcAfterWarranty = toStringVal(mapRoot.get('additionalAmcAfterWarranty'));
            String strTransportationCharges = toStringVal(mapRoot.get('transportationCharges'));
            String strAdditionalWarrantyTerms = toStringVal(mapRoot.get('additionalWarrantyTerms'));

            Boolean blnIncludeIqoq = toBoolean(mapRoot.get('includeIqoq'));
            Boolean blnIncludePq = toBoolean(mapRoot.get('includePq'));
            Boolean blnIncludeAmc = toBoolean(mapRoot.get('includeAmc'));
            Boolean blnIncludeTransportation = toBoolean(mapRoot.get('includeTransportation'));
            Boolean blnIncludeAdditionalWarranty = toBoolean(mapRoot.get('includeAdditionalWarranty'));

            String strEnterIqoqValue = toStringVal(mapRoot.get('enterIqoqValue'));
            String strEnterPqValue = toStringVal(mapRoot.get('enterPqValue'));
            String strEnterAmcNoOfMonths = toStringVal(mapRoot.get('enterAmcValue'));
            String strEnterAmcValue2 = toStringVal(mapRoot.get('enterAmcValue2'));
            String strTransportationChargesValue = toStringVal(mapRoot.get('transChargesValue'));
            String strAdditionalWarrantyTermsValue = toStringVal(mapRoot.get('addlWarrantyTermsValue'));
            String strEnterNoOfYears = toStringVal(mapRoot.get('enterNoOfYears'));
            String strPlaceOfSupply = toStringVal(mapRoot.get('placeOfSupply'));

            // Selections
            List<QuoteProductDTO.SelectionDTO> listSelections = new List<QuoteProductDTO.SelectionDTO>();
            Object rawSelections = mapRoot.get('selections');
            if (rawSelections instanceof List<Object>) {
                for (Object o : (List<Object>) rawSelections) {
                    if (!(o instanceof Map<String, Object>)) continue;
                    Map<String, Object> m = (Map<String, Object>) o;
                    QuoteProductDTO.SelectionDTO dto = new QuoteProductDTO.SelectionDTO();
                    dto.pricebookEntryId = (Id) toId(m.get('pricebookEntryId'));
                    dto.quantity         = toDecimal(m.get('quantity'));
                    dto.listPrice        = toDecimal(m.get('listPrice'));
                    dto.unitPriceOverride = toDecimal(m.get('unitPriceOverride'));
                    dto.isFOC            = toBoolean(m.get('isFOC'));
                    dto.isOptional       = toBoolean(m.get('isOptional'));
                    dto.listPriceEdited  = toBoolean(m.get('listPriceEdited'));
                    dto.discount         = toDecimal(m.get('discount'));
                    dto.productCode      = toStringVal(m.get('productCode'));
                    dto.productName      = toStringVal(m.get('productName'));
                    dto.approvalComments = toStringVal(m.get('approvalComments'));
                    listSelections.add(dto);
                }
            }

            // FOC Items
            List<QuoteProductDTO.FocItemDTO> listFocItems = new List<QuoteProductDTO.FocItemDTO>();
            Object rawFoc = mapRoot.get('focItems');
            System.debug('rawFoc' + rawFoc);
            if (rawFoc instanceof List<Object>) {
                for (Object o : (List<Object>) rawFoc) {
                    if (!(o instanceof Map<String, Object>)) continue;
                    Map<String, Object> m = (Map<String, Object>) o;
                    QuoteProductDTO.FocItemDTO f = new QuoteProductDTO.FocItemDTO();
                    f.inkarpFOC  = toBoolean(m.get('inkarpFOC'));
                    f.productId  = (Id) toId(m.get('productId'));
                    f.brand      = toStringVal(m.get('brand'));
                    f.description = toStringVal(m.get('description'));
                    f.quantity   = toDecimal(m.get('quantity'));
                    f.valueInclGst = toDecimal(m.get('valueInclGst'));
                    // New pricing fields
                    f.focListPrice = toDecimal(m.get('focListPrice'));
                    f.focDiscount = toDecimal(m.get('focDiscount'));
                    f.focUnitSalesPrice = toDecimal(m.get('focUnitSalesPrice'));
                    f.fileName   = toStringVal(m.get('fileName'));
                    f.fileBase64 = toStringVal(m.get('fileBase64'));
                    f.includeInQuote = toBoolean(m.get('includeInQuote'));
                    f.thirdPartyProductName = toStringVal(m.get('thirdPartyProductName'));
                    listFocItems.add(f);
                }
            }

            // Optional Products
            List<QuoteProductDTO.OptionalItemDTO> listOptionalItems = new List<QuoteProductDTO.OptionalItemDTO>();
            Object rawOptional = mapRoot.get('optionalItems');
            if (rawOptional instanceof List<Object>) {
                for (Object o : (List<Object>) rawOptional) {
                    if (!(o instanceof Map<String, Object>)) continue;
                    Map<String, Object> m = (Map<String, Object>) o;
                    QuoteProductDTO.OptionalItemDTO opt = new QuoteProductDTO.OptionalItemDTO();
                    opt.pricebookEntryId = (Id) toId(m.get('pricebookEntryId'));
                    opt.productId   = (Id) toId(m.get('productId'));
                    opt.productName = toStringVal(m.get('productName'));
                    if (String.isBlank(opt.productName)) opt.productName = toStringVal(m.get('name'));
                    opt.productCode = toStringVal(m.get('productCode'));
                    if (String.isBlank(opt.productCode)) opt.productCode = toStringVal(m.get('code'));
                    opt.quantity    = toDecimal(m.get('quantity'));
                    opt.unitPrice   = toDecimal(m.get('unitPrice'));
                    opt.brand       = toStringVal(m.get('brand'));
                    opt.description = toStringVal(m.get('description'));
                    opt.includeInQuote = toBoolean(m.get('includeInQuote'));
                    listOptionalItems.add(opt);
                }
            }

            // Build extras wrapper to keep parameter count under Apex limit
            OpportunityQuoteProductService.ExtraQuoteOptions extras = new OpportunityQuoteProductService.ExtraQuoteOptions();
            extras.additionalAmcAfterWarranty = strAdditionalAmcAfterWarranty;
            extras.transportationCharges = strTransportationCharges;
            extras.additionalWarrantyTerms = strAdditionalWarrantyTerms;
            extras.quotationTerms = strQuotationTerms;
            extras.enterNoOfYears = strEnterNoOfYears;

            extras.includeIqoq = blnIncludeIqoq;
            extras.includePq = blnIncludePq;
            extras.includeAmc = blnIncludeAmc;
            extras.includeTransportation = blnIncludeTransportation;
            extras.includeAdditionalWarranty = blnIncludeAdditionalWarranty;

            extras.enterIqoqValue = strEnterIqoqValue;
            extras.enterPqValue = strEnterPqValue;
            extras.enterAmcNoOfMonths = strEnterAmcNoOfMonths;
            extras.enterAmcValue2 = strEnterAmcValue2;
            extras.transportationChargesValue = strTransportationChargesValue;
            extras.additionalWarrantyTermsValue = strAdditionalWarrantyTermsValue;
            extras.poDate = dtPoDate;
            if (extras.poDate == null && String.isNotBlank(strPoDateRaw)) {
                throw new AuraHandledException('PO Date could not be parsed from value: ' + strPoDateRaw);
            }
            extras.placeOfSupply = strPlaceOfSupply;

            return OpportunityQuoteProductService.upsertAll(
                idOpportunity, idPricebook, listSelections, isCustomLP,
                listFocItems, listOptionalItems, strPaymentTerms, idQuote,
                strQuotationType, strIqOq, strPq,
                strPoNumber, strPoValue,
                strQuoteFileName, strQuoteFileBase64,
                strDeliveryTerms, strWarrantyTerms, strAmc, strQuoteSubject,
                extras
            );

        } catch (AuraHandledException ahe) {
            // ── KEY FIX: re-throw AuraHandledExceptions from the service as-is
            // so the real DML error message reaches the LWC instead of being
            // swallowed and replaced with "Script-thrown exception"
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException('Save failed: ' + e.getMessage());
        }
    }

    // ── Helpers ───────────────────────────────────────────────────────────

    private static String toStringVal(Object o) {
        return (o == null) ? null : String.valueOf(o);
    }
    private static Object toId(Object o) {
        if (o == null) return null;
        String s = String.valueOf(o);
        return String.isBlank(s) ? null : (Object) s;
    }
    private static Boolean toBoolean(Object o) {
        if (o == null) return false;
        if (o instanceof Boolean) return (Boolean) o;
        String s = String.valueOf(o);
        return 'true'.equalsIgnoreCase(s) || '1'.equals(s);
    }
    private static Decimal toDecimal(Object o) {
        if (o == null) return null;
        if (o instanceof Decimal) return (Decimal) o;
        String s = String.valueOf(o);
        if (String.isBlank(s)) return null;
        try {
            return Decimal.valueOf(s);
        } catch (Exception ex) {
            return null;
        }
    }
    private static Date toDateVal(Object o) {
        if (o == null) return null;
        if (o instanceof Date) return (Date) o;

        String s = String.valueOf(o);
        if (String.isBlank(s)) return null;

        s = s.trim();
        if (s.contains('T')) {
            s = s.substring(0, s.indexOf('T'));
        }
        if (s.contains(' ')) {
            s = s.substring(0, s.indexOf(' '));
        }

        try {
            return Date.valueOf(s);
        } catch (Exception ex) {
            try {
                List<String> listDateParts = s.split('/');
                if (listDateParts.size() == 3) {
                    Integer intFirst = Integer.valueOf(listDateParts[0]);
                    Integer intSecond = Integer.valueOf(listDateParts[1]);
                    Integer intThird = Integer.valueOf(listDateParts[2]);

                    if (String.valueOf(intFirst).length() == 4) {
                        return Date.newInstance(intFirst, intSecond, intThird);
                    }
                    return Date.newInstance(intThird, intSecond, intFirst);
                }
            } catch (Exception ignored) {
                // fall through
            }
            return null;
        }
    }
}