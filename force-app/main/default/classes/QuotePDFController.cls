public class QuotePDFController 
{
    @AuraEnabled
    public PdfWrapper objwrap{get; set;}
    
    public integer nextversionnumber {get; private set;}
    public string versionlabel{get; private set;}
  
    public QuotePDFController()
    {
        String quoteID = Apexpages.currentPage().getParameters().get('recId');
        PdfWrapper objwrapper = new PdfWrapper();
        objwrapper.cleanDescriptions  = new Map<Id, String>();
objwrapper.cleanSpecifications = new Map<Id, String>();
        Quote allFields = [SELECT Id, Name, Opportunity.Name, Opportunity.Vendor__c, Payment_Terms__c, New_Payment_Terms__c, Place_of_Supply__c, Delivery_Terms__c, Additional_Products__c, Quote_Subject__c,
                           Warranty_Terms__c, Opportunity.Vendor__r.Order_In_Favor__c, CGST__c, IGST__c, SGST__c, QuoteNumber, Quotation_Date__c, Custom_LP_On_Quote__c,
                           Account.Name, Account.Job_Title__c, Account.BillingStreet, Account.BillingCity, Account.BillingState, Account.BillingPostalCode, Contact.Name, Contact.Title, Contact.Designation__c, CurrencyIsoCode, BillingName, BillingStreet, TotalPrice, Discount, QuoteToName, Total_Quantity__c, Total_Sale_Price__c, Total_List_Price__c,
                           Grand_Total__c, BillingCity, BillingState, BillingPostalCode, BillingCountry, Opportunity.Vendor__r.Name, Custom_Subject_on_Quote__c,
                           Sales_In_Charge__r.E_Signature__c, Sales_In_Charge__r.Name, Sales_In_Charge__r.Designation__c, Sales_In_Charge__r.MobilePhone, Sales_In_Charge__r.Email, Owner.Name, Owner.Email, Quotation_Type__c, Total_Ct_Unit_Sale_Price__c,
                           Hide_Product_Description__c, Quotation_Terms__c, Offer_Validity__c, Cost_of_IQ_OQ__c, IQ_OQ__c, LP_required_on_Quote__c, contact.salutation, AMC__c, Remarks__c,
                           Quote_FOC__c, Optional_Products__c,
                           Enter_No_of_Years__c, Enter_ValueIQOQ__c, Enter_ValuePQ__c, Enter_ValueAMC__c, Transportation_Charges_Value__c, Additional_Warranty_Terms_Value__c,
                           Include_in_Quote_IQ_OQ__c, Include_in_Quote_PQ__c, Include_in_Quote_AMC__c, Include_in_Quote_Transportation_Charges__c, Include_in_Quote_Additional_Warranty__c
                           FROM Quote WHERE Id = :quoteID];


        // Check if Place_of_Supply is one of the Telangana cities from custom label
Set<String> telanganaSet = new Set<String>();
String labelVal = Label.Telangana_Cities;
if (!String.isBlank(labelVal)) {
    for (String city : labelVal.split(',')) {
        telanganaSet.add(city.trim().toLowerCase());
    }
}
String pos = (allFields.Place_of_Supply__c != null) 
    ? allFields.Place_of_Supply__c.trim().toLowerCase() 
    : '';
objwrapper.isTelangana = telanganaSet.contains(pos);

        objwrapper.grandTotalInWords = (allFields.Grand_Total__c != null)
            ? numberToWords(allFields.Grand_Total__c, allFields.CurrencyIsoCode)
            : '';

        User ownerUser = [SELECT Id, Name, Email, MobilePhone, E_Signature__c, Designation__c 
                          FROM User WHERE Id = :allFields.OwnerId];
        objwrapper.ownerDesignation = ownerUser.Designation__c;
        objwrapper.ownerESignature  = ownerUser.E_Signature__c;
        objwrapper.ownerName        = ownerUser.Name;
        objwrapper.ownerEmail       = ownerUser.Email;
        objwrapper.ownerPhone       = ownerUser.MobilePhone;

        Decimal decComputedListPriceTotal = 0;
        Decimal decComputedUnitSalesTotal = 0;
        for (QuoteLineItem oli : [
            SELECT Quantity, ListPrice, List_Price__c, UnitPrice, Unit_Sales_Price__c, TotalPrice
            FROM QuoteLineItem
            WHERE QuoteId = :quoteID
        ]) {
            Decimal decQty = (oli.Quantity == null) ? 0 : oli.Quantity;
            Decimal decListPrice = (oli.List_Price__c != null) ? oli.List_Price__c : oli.ListPrice;
            Decimal decUnitSales = (oli.Unit_Sales_Price__c != null) ? oli.Unit_Sales_Price__c : oli.UnitPrice;
            if (decListPrice != null) {
                decComputedListPriceTotal += (decListPrice * decQty);
            }
            if (decUnitSales != null) {
                decComputedUnitSalesTotal += (decUnitSales * decQty);
            } else if (oli.TotalPrice != null) {
                decComputedUnitSalesTotal += oli.TotalPrice;
            }
        }

        objwrapper.fmtTotalPrice           = inr(allFields.TotalPrice);
        objwrapper.fmtTotalListPrice       = inr(decComputedListPriceTotal);
        objwrapper.fmtTotalCtUnitSalePrice = inr(decComputedUnitSalesTotal);
        objwrapper.fmtTotalSalePrice       = inr(decComputedUnitSalesTotal);
        objwrapper.fmtGrandTotal           = inr(allFields.Grand_Total__c);
        objwrapper.fmtCgst                 = inr(allFields.CGST__c);
        objwrapper.fmtSgst                 = inr(allFields.SGST__c);
        objwrapper.fmtIgst                 = inr(allFields.IGST__c);

        String oppName = (allFields.Opportunity != null ? allFields.Opportunity.Name : '');
        String baseTitlePrefix = (allFields.Name != null ? allFields.Name : '') + '_' + oppName + '_v';

        List<ContentDocumentLink> existingPdfLinks = [
            SELECT Id, ContentDocument.LatestPublishedVersion.Title
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :quoteID
              AND ContentDocument.LatestPublishedVersion.Title LIKE : (baseTitlePrefix + '%')
        ];
        nextVersionNumber = existingPdfLinks.size() + 1;
        versionLabel = 'V-' + String.valueOf(nextVersionNumber);

        // ── Query oliRecords AFTER allFields ─────────────────────────────────
        List<QuoteLineItem> oliRecords = [
            SELECT Id, Description, HSN_SAC_No__c, Subtotal, ListPrice, Quantity, TotalPrice, Discount, Discount_Calculated__c, Product2.Product_Image__c,
                   Product2.Name, Product2.Part_Number__c, Product2.ProductCode, Product2.Product_Specifications__c, Ct_Unit_Sale_Price__c, List_Price__c,
                   Product2.Description, Product2.Vendor_Name__c, Unit_Sales_Price__c, UnitPrice, CurrencyIsoCode, LineNumber, SortOrder
            FROM QuoteLineItem WHERE QuoteId = :quoteID
            ORDER BY SortOrder
        ];

        for (QuoteLineItem oli : oliRecords) {
            if (String.isNotBlank(oli.Product2.Description)) {
                String cleaned = oli.Product2.Description;
                cleaned = cleaned.replaceAll('(?i)font-family\\s*:\\s*[^;]+;?', '');
                cleaned = cleaned.replaceAll('(?i)font-size\\s*:\\s*[^;]+;?', '');
                cleaned = cleaned.replaceAll('(?i)style=\\s*"\\s*"', '');
                cleaned = cleaned.replaceAll('(?i)style=\\s*\'\\s*\'', '');
                objwrapper.cleanDescriptions.put(oli.Id, cleaned);
            }
            if (String.isNotBlank(oli.Product2.Product_Specifications__c)) {
                String cleaned = oli.Product2.Product_Specifications__c;
                cleaned = cleaned.replaceAll('(?i)font-family\\s*:\\s*[^;]+;?', '');
                cleaned = cleaned.replaceAll('(?i)font-size\\s*:\\s*[^;]+;?', '');
                cleaned = cleaned.replaceAll('(?i)style=\\s*"\\s*"', '');
                cleaned = cleaned.replaceAll('(?i)style=\\s*\'\\s*\'', '');
                objwrapper.cleanSpecifications.put(oli.Id, cleaned);
            }
        }

        // ── Build listOLIView AFTER oliRecords is queried ────────────────────
        objwrapper.listOLIView = new List<LineItemView>();
        for (QuoteLineItem oli : oliRecords) {
            LineItemView lv = new LineItemView();
            lv.oli            = oli;
            lv.fmtListPrice      = inr(oli.List_Price__c != null ? oli.List_Price__c : oli.ListPrice);
            lv.fmtUnitPrice      = inr(oli.UnitPrice);
            lv.fmtUnitSalesPrice = inr(oli.Unit_Sales_Price__c);
            lv.fmtTotalPrice     = inr(oli.TotalPrice);
            objwrapper.listOLIView.add(lv);
        }

        // ── Resolve billing address: use Quote field, fall back to Account when blank ──
        Account acct = allFields.Account;
        objwrapper.addrStreet     = String.isNotBlank(allFields.BillingStreet)     ? allFields.BillingStreet
                                    : (acct != null ? acct.BillingStreet : null);
        objwrapper.addrCity       = String.isNotBlank(allFields.BillingCity)       ? allFields.BillingCity
                                    : (acct != null ? acct.BillingCity : null);
        objwrapper.addrState      = String.isNotBlank(allFields.BillingState)      ? allFields.BillingState
                                    : (acct != null ? acct.BillingState : null);
        objwrapper.addrPostalCode = String.isNotBlank(allFields.BillingPostalCode) ? allFields.BillingPostalCode
                                    : (acct != null ? acct.BillingPostalCode : null);

        objwrapper.quote        = allFields;
        objwrapper.listOLI      = oliRecords;
        objwrapper.listFOC      = new List<FocItemView>();
        objwrapper.listOptional = new List<OptionalItemView>();

        objwrapper.showInrEquivalent = false;
        objwrapper.exchangeRate      = null;
        objwrapper.totalPriceInr     = null;
        objwrapper.grandTotalInr     = null;
        objwrapper.fmtGrandTotalInr  = '';

        if (allFields.CurrencyIsoCode != 'INR') {
            try {
                List<Exchange_Rate__mdt> rates = [
                    SELECT Rate__c, Effective_Date__c
                    FROM Exchange_Rate__mdt
                    WHERE Currency_Code__c = :allFields.CurrencyIsoCode
                    ORDER BY Effective_Date__c DESC
                    LIMIT 1
                ];
                if (!rates.isEmpty() && rates[0].Rate__c != null) {
                    Decimal rate = rates[0].Rate__c;
                    objwrapper.exchangeRate = rate;
                    if (allFields.TotalPrice != null)     objwrapper.totalPriceInr = allFields.TotalPrice * rate;
                    if (allFields.Grand_Total__c != null) objwrapper.grandTotalInr = allFields.Grand_Total__c * rate;
                    objwrapper.fmtGrandTotalInr  = inr(objwrapper.grandTotalInr);
                    objwrapper.showInrEquivalent = true;
                }
            } catch (Exception e) { }
        }

        Set<Id>     setProdIds           = new Set<Id>();
        Set<String> setProdCodesFallback = new Set<String>();

        List<Map<String, Object>> focRawList = new List<Map<String, Object>>();
        try {
            String focJson = (String) allFields.get('Quote_FOC__c');
            if (!String.isBlank(focJson)) {
                Object parsedFoc = JSON.deserializeUntyped(focJson);
                if (parsedFoc instanceof List<Object>) {
                    for (Object o : (List<Object>) parsedFoc) {
                        if (o instanceof Map<String, Object>) {
                            focRawList.add((Map<String, Object>) o);
                            Id pid = (Id) toId(((Map<String, Object>) o).get('productId'));
                            if (pid != null) setProdIds.add(pid);
                        }
                    }
                }
            }
        } catch (Exception e) { }

        if (focRawList.isEmpty()) {
            try {
                List<Free_Of_Cost_Supplies__c> listFocRecs = [
                    SELECT Id, Product__c, Brand__c, Description__c, Quantity__c, Value__c,
                           Inkarp_FOC__c, Include_FOC_Item_in_Quote__c, Product_Name__c,
                           FOC_List_Price__c, FOC_Discount__c
                    FROM Free_Of_Cost_Supplies__c
                    WHERE Quote__c = :quoteID AND Include_FOC_Item_in_Quote__c = true
                ];
                for (Free_Of_Cost_Supplies__c fr : listFocRecs) {
                    Map<String, Object> m2 = new Map<String, Object>();
                    m2.put('includeInQuote', true);
                    m2.put('inkarpFOC', fr.Inkarp_FOC__c);
                    m2.put('thirdPartyProductName', fr.Product_Name__c);
                    if (fr.Product__c != null) { m2.put('productId', fr.Product__c); setProdIds.add(fr.Product__c); }
                    m2.put('brand', fr.Brand__c);
                    m2.put('quantity', fr.Quantity__c);
                    m2.put('valueInclGst', fr.Value__c);
                    m2.put('focListPrice', fr.FOC_List_Price__c);
                    m2.put('focDiscount', fr.FOC_Discount__c);
                    focRawList.add(m2);
                }
            } catch (Exception e) { }
        }

        List<Map<String, Object>> optRawList = new List<Map<String, Object>>();
        try {
            String optJson = (String) allFields.get('Optional_Products__c');
            if (!String.isBlank(optJson)) {
                Object parsedOpt = JSON.deserializeUntyped(optJson);
                if (parsedOpt instanceof List<Object>) {
                    for (Object o : (List<Object>) parsedOpt) {
                        if (o instanceof Map<String, Object>) {
                            Map<String, Object> m = (Map<String, Object>) o;
                            optRawList.add(m);
                            Id pid = (Id) toId(m.get('productId'));
                            if (pid != null) setProdIds.add(pid);
                            String pcode = toStr(m.get('productCode'));
                            if (!String.isBlank(pcode)) setProdCodesFallback.add(pcode);
                        }
                    }
                }
            }
        } catch (Exception e) { }

        Map<Id, Product2> mapP2ById = new Map<Id, Product2>();
        if (!setProdIds.isEmpty()) {
            for (Product2 p : [
                SELECT Id, Name, ProductCode, Part_Number__c, Vendor_Name__c, Vendor_Principal__r.Name, HSN_SAC_No__c, Product_Image__c
                FROM Product2 WHERE Id IN :setProdIds
            ]) {
                mapP2ById.put(p.Id, p);
            }
        }
        Map<String, Product2> mapP2ByCode = new Map<String, Product2>();
        if (!setProdCodesFallback.isEmpty()) {
            for (Product2 p : [
                SELECT Id, Name, ProductCode, Part_Number__c, Vendor_Name__c, Vendor_Principal__r.Name, HSN_SAC_No__c, Product_Image__c
                FROM Product2 WHERE ProductCode IN :setProdCodesFallback
            ]) {
                if (p.ProductCode != null && !mapP2ByCode.containsKey(p.ProductCode)) mapP2ByCode.put(p.ProductCode, p);
            }
        }

        for (Map<String, Object> m : focRawList) {
            Boolean include = toBool(m.get('includeInQuote'));
            if (include == false) continue;
            FocItemView fv  = new FocItemView();
            Id pid          = (Id) toId(m.get('productId'));
            fv.quantity     = toDec(m.get('quantity'));
            fv.valueInclGst = toDec(m.get('valueInclGst'));
            fv.brand        = toStr(m.get('brand'));
            fv.inkarpFOC    = toBool(m.get('inkarpFOC'));
            fv.listPrice    = toDec(m.get('focListPrice'));
            fv.discount     = toDec(m.get('focDiscount'));
            fv.fmtValueInclGst = inr(fv.valueInclGst);
            fv.fmtListPrice    = inr(fv.listPrice);
            // Unit Sales Price (for Inkarp): derive from ListPrice + Discount, else from Value/Qty
            if (fv.inkarpFOC == true) {
                // Prefer Value/Qty if present (covers historical data), else derive from ListPrice & Discount
                Decimal unitSales = null;
                if (fv.valueInclGst != null && fv.quantity != null && fv.quantity > 0) {
                    unitSales = fv.valueInclGst / fv.quantity;
                } else if (fv.listPrice != null && fv.discount != null) {
                    unitSales = fv.listPrice * (1 - (fv.discount / 100));
                } else if (fv.listPrice != null) {
                    unitSales = fv.listPrice;
                }
                fv.unitSalesPrice = unitSales;
                fv.fmtUnitSalesPrice = inr(unitSales);
            }
            // Format discount: prefer recompute from list vs unitSales when possible, else use stored discount
            Decimal displayDisc = null;
            if (fv.inkarpFOC == true && fv.listPrice != null && fv.unitSalesPrice != null && fv.listPrice > 0) {
                displayDisc = (1 - (fv.unitSalesPrice / fv.listPrice)) * 100;
            } else {
                displayDisc = fv.discount;
            }
            if (displayDisc == null || displayDisc == 0) {
                fv.fmtDiscount = '';
            } else {
                Decimal dd = displayDisc.setScale(2, RoundingMode.HALF_UP);
                fv.fmtDiscount = dd.stripTrailingZeros().toPlainString() + '%';
            }
            Product2 p = (pid != null) ? mapP2ById.get(pid) : null;
            if (p == null) { String pcode = toStr(m.get('productCode')); if (!String.isBlank(pcode)) p = mapP2ByCode.get(pcode); }
            if (p != null) {
                fv.productName = p.Name;
                fv.productCode = p.ProductCode;
                fv.partNumber  = (String) p.get('Part_Number__c');
                fv.vendorName  = (String) p.get('Vendor_Name__c');
                fv.hsnSac      = (String) p.get('HSN_SAC_No__c');
                String focImg  = (String) p.get('Product_Image__c');
                if (String.isNotBlank(focImg)) {
                    focImg = focImg.replaceAll('(?i)<p>', '').replaceAll('(?i)</p>', '').replaceAll('(?i)<img ', '<img style="max-width:100%; max-height:240px; height:auto; display:block;" ');
                    fv.productImageHtml = focImg;
                }
                if (String.isBlank(fv.brand)) fv.brand = fv.vendorName;
            } else {
                String tpName  = toStr(m.get('thirdPartyProductName'));
                fv.productName = String.isNotBlank(tpName) ? tpName : toStr(m.get('productName'));
                fv.productCode = toStr(m.get('productCode'));
            }
            objwrapper.listFOC.add(fv);
        }

        for (Map<String, Object> m : optRawList) {
            Boolean include = toBool(m.get('includeInQuote'));
            if (include == false) continue;
            OptionalItemView ov = new OptionalItemView();
            Id pid    = (Id) toId(m.get('productId'));
            ov.quantity  = toDec(m.get('quantity'));
            ov.unitPrice = toDec(m.get('unitPrice'));
            Decimal decUnit = (ov.unitPrice == null) ? 0 : ov.unitPrice;
            Decimal decQty  = (ov.quantity == null || ov.quantity == 0) ? 1 : ov.quantity;
            ov.totalValue = decUnit * decQty;
            ov.unitSalesPrice = decUnit;
            ov.totalPrice     = ov.unitSalesPrice * decQty;
            ov.fmtUnitPrice      = inr(ov.unitPrice);
            ov.fmtUnitSalesPrice = inr(ov.unitSalesPrice);
            ov.fmtTotalPrice     = inr(ov.totalPrice);
            Product2 p = (pid != null) ? mapP2ById.get(pid) : null;
            if (p == null) { String pcode = toStr(m.get('productCode')); if (!String.isBlank(pcode)) p = mapP2ByCode.get(pcode); }
            if (p != null) {
                ov.productName = p.Name;
                ov.productCode = p.ProductCode;
                ov.partNumber  = (String) p.get('Part_Number__c');
                ov.vendorName  = (String) p.get('Vendor_Name__c');
                ov.hsnSac      = (String) p.get('HSN_SAC_No__c');
                ov.brand       = p.Vendor_Principal__r != null ? p.Vendor_Principal__r.Name : ov.vendorName;
                String optImg  = (String) p.get('Product_Image__c');
                if (String.isNotBlank(optImg)) {
                    optImg = optImg.replaceAll('(?i)<p>', '').replaceAll('(?i)</p>', '').replaceAll('(?i)<img ', '<img width="240" height="240" ');
                    ov.productImageHtml = optImg;
                }
            } else {
                ov.productName = toStr(m.get('productName'));
                ov.productCode = toStr(m.get('productCode'));
            }
            objwrapper.listOptional.add(ov);
        }

        // ── Format additional values for the summary table ───────────────────
        String cur = allFields.CurrencyIsoCode;
        objwrapper.fmtIqoqValue = (allFields.Enter_ValueIQOQ__c != null)
            ? (cur == 'INR' ? inr(allFields.Enter_ValueIQOQ__c) : getFormattedCurrency(allFields.Enter_ValueIQOQ__c, cur)) : '';
        objwrapper.fmtPqValue = (allFields.Enter_ValuePQ__c != null)
            ? (cur == 'INR' ? inr(allFields.Enter_ValuePQ__c) : getFormattedCurrency(allFields.Enter_ValuePQ__c, cur)) : '';
        objwrapper.fmtAmcEnterValue = (allFields.Enter_ValueAMC__c != null)
            ? (cur == 'INR' ? inr(allFields.Enter_ValueAMC__c) : getFormattedCurrency(allFields.Enter_ValueAMC__c, cur)) : '';
        objwrapper.amcMonthsLabel = (allFields.AMC__c == null) ? '' : 'AMC - Enter No of Months';
        objwrapper.amcMonthsValue = allFields.AMC__c;
        objwrapper.fmtTransportationChargesValue = (allFields.Transportation_Charges_Value__c != null)
            ? (cur == 'INR' ? inr(allFields.Transportation_Charges_Value__c) : getFormattedCurrency(allFields.Transportation_Charges_Value__c, cur)) : '';
        objwrapper.fmtAdditionalWarrantyValue = (allFields.Additional_Warranty_Terms_Value__c != null)
            ? (cur == 'INR' ? inr(allFields.Additional_Warranty_Terms_Value__c) : getFormattedCurrency(allFields.Additional_Warranty_Terms_Value__c, cur)) : '';
        objwrapper.additionalWarrantyYearsLabel = (allFields.Enter_No_of_Years__c == null) ? '' : 'Additional Warranty Terms - Enter No of Years';
        objwrapper.additionalWarrantyYearsValue = allFields.Enter_No_of_Years__c;

        // ── Related Vendors (Principals) for foreign-currency T&C ────────────
        // Build per-vendor groupings so "Name, Country" stays paired per principal.
        List<String> principalNames        = new List<String>(); // just names, comma-separated
        List<String> principalNameCountry  = new List<String>(); // "Name, Country" per vendor, joined with "; "
        List<String> principalSupplierLines= new List<String>(); // "Name | Address | Country" per vendor, joined with <br/>
        List<String> principalBanks        = new List<String>();
        if (allFields.OpportunityId != null) {
            for (Related_Vendor__c rv : [
                SELECT Account__r.Name, Account__r.BillingStreet, Account__r.BillingCity,
                       Account__r.BillingState, Account__r.BillingPostalCode, Account__r.BillingCountry, Account__r.Description, Account__r.Order_In_Favor__c,
                       Account__r.Bank_Name__c, Account__r.Branch_Name__c, Account__r.Account_Number__c,
                       Account__r.IFSC_Code__c, Account__r.SWIFT_Code__c, Account__r.Bank_Address__c
                FROM Related_Vendor__c
                WHERE Opportunity__c = :allFields.OpportunityId AND Account__c != null
            ]) {
                if (rv.Account__r == null) continue;
                String name    = String.isNotBlank(rv.Account__r.Name) ? rv.Account__r.Name : '';
                // String country = String.isNotBlank(rv.Account__r.BillingCountry) ? rv.Account__r.BillingCountry : ''; on 04-08-2026 i comment this line
                String country = String.isNotBlank(rv.Account__r.Description) ? rv.Account__r.Description : '';
                if (String.isNotBlank(name)) principalNames.add(name);
                // Name + Country pair (skip blanks gracefully)
                if (String.isNotBlank(name) && String.isNotBlank(country)) {
                    principalNameCountry.add(name + ', ' + country);
                } else if (String.isNotBlank(name)) {
                    principalNameCountry.add(name);
                } else if (String.isNotBlank(country)) {
                    principalNameCountry.add(country);
                }
                // Full supplier block (Name / Address / Country) per vendor
                List<String> addrParts = new List<String>();
                //if (String.isNotBlank(rv.Account__r.BillingStreet))     addrParts.add(rv.Account__r.BillingStreet);
                //if (String.isNotBlank(rv.Account__r.BillingCity))       addrParts.add(rv.Account__r.BillingCity);
                //if (String.isNotBlank(rv.Account__r.BillingState))      addrParts.add(rv.Account__r.BillingState);
                //if (String.isNotBlank(rv.Account__r.BillingPostalCode)) addrParts.add(rv.Account__r.BillingPostalCode);
                  if (String.isNotBlank(rv.Account__r.Order_In_Favor__c)) addrParts.add(rv.Account__r.Order_In_Favor__c);
                String addr = String.join(addrParts, ', ');
                List<String> lineParts = new List<String>();
                if (String.isNotBlank(name))    lineParts.add('<b>' + name + '</b>');
                if (String.isNotBlank(addr))    lineParts.add(addr);
                //if (String.isNotBlank(country)) lineParts.add(country);
                if (!lineParts.isEmpty()) principalSupplierLines.add(String.join(lineParts, '<br/>'));
                // Bank — structured multi-line per vendor
                List<String> bankRow1 = new List<String>();
                if (rv.Account__r.Account_Number__c != null)         bankRow1.add('A/C: ' + String.valueOf(rv.Account__r.Account_Number__c));
                List<String> bankRow2 = new List<String>();
                if (String.isNotBlank(rv.Account__r.Bank_Name__c))   bankRow2.add('Bank: ' + rv.Account__r.Bank_Name__c);
                if (String.isNotBlank(rv.Account__r.Branch_Name__c)) bankRow2.add('Branch: ' + rv.Account__r.Branch_Name__c);
                if (String.isNotBlank(rv.Account__r.IFSC_Code__c))   bankRow2.add('IFSC: ' + rv.Account__r.IFSC_Code__c);
                if (String.isNotBlank(rv.Account__r.SWIFT_Code__c))  bankRow2.add('SWIFT: ' + rv.Account__r.SWIFT_Code__c);
                List<String> bankLines = new List<String>();
                if (String.isNotBlank(name)) bankLines.add('<b>' + name + '</b>');
                if (!bankRow1.isEmpty()) bankLines.add(String.join(bankRow1, ', '));
                if (!bankRow2.isEmpty()) bankLines.add(String.join(bankRow2, ', '));
                if (String.isNotBlank(rv.Account__r.Bank_Address__c)) bankLines.add('Bank Address: ' + rv.Account__r.Bank_Address__c);
                if (bankLines.size() > (String.isNotBlank(name) ? 1 : 0)) {
                    principalBanks.add(String.join(bankLines, '<br/>'));
                }
            }
        }
        objwrapper.principalNames        = String.join(principalNames, ', ');
        objwrapper.principalNameCountry  = String.join(principalNameCountry, '; ');
        objwrapper.principalSupplierHtml = String.join(principalSupplierLines, '<br/><br/>');
        objwrapper.principalBankDetails  = String.join(principalBanks, '<br/><br/>');

        objwrap = objwrapper;
    }

    // ── Indian number formatting ──────────────────────────────────────────────
    private static String inr(Decimal val) {
        if (val == null) return '';
        Long intPart = val.longValue();
        Long paise   = Math.abs(Math.round((val - intPart) * 100));
        String decimals = (paise < 10 ? '0' : '') + String.valueOf(paise);
        String s = String.valueOf(Math.abs(intPart));
        String result = '';
        if (s.length() <= 3) {
            result = s;
        } else {
            result = s.substring(s.length() - 3);
            s = s.substring(0, s.length() - 3);
            while (s.length() > 2) {
                result = s.substring(s.length() - 2) + ',' + result;
                s = s.substring(0, s.length() - 2);
            }
            if (s.length() > 0) result = s + ',' + result;
        }
        if (val < 0) result = '-' + result;
        return result + '.' + decimals;
    }

    // ── Amount in words ───────────────────────────────────────────────────────
    private static String numberToWords(Decimal amount, String currCode) {
        if (amount == null) return '';
        Long rupees = amount.longValue();
        Long paise  = Math.round((amount - rupees) * 100);
        String words  = intToWords(rupees);
        String result = words + (currCode == 'INR' ? ' Rupees' : (' ' + currCode));
        if (paise > 0) result += ' and ' + intToWords(paise) + ' Paise';
        result += ' Only';
        return result;
    }

    private static String intToWords(Long n) {
        if (n == null || n <= 0) return 'Zero';
        String[] ones = new String[]{'','One','Two','Three','Four','Five','Six','Seven','Eight','Nine',
            'Ten','Eleven','Twelve','Thirteen','Fourteen','Fifteen','Sixteen','Seventeen','Eighteen','Nineteen'};
        String[] tens = new String[]{'','','Twenty','Thirty','Forty','Fifty','Sixty','Seventy','Eighty','Ninety'};
        String result = '';
        if (n >= 10000000) { result += intToWords(n / 10000000) + ' Crore ';    n = Math.mod(n, 10000000); }
        if (n >= 100000)   { result += intToWords(n / 100000)   + ' Lakh ';     n = Math.mod(n, 100000); }
        if (n >= 1000)     { result += intToWords(n / 1000)     + ' Thousand '; n = Math.mod(n, 1000); }
        if (n >= 100)      { result += ones[(Integer)(n / 100)] + ' Hundred ';  n = Math.mod(n, 100); }
        if (n >= 20)       { result += tens[(Integer)(n / 10)]  + ' ';           n = Math.mod(n, 10); }
        if (n > 0)           result += ones[(Integer)n] + ' ';
        return result.trim();
    }

    public String getFormattedCurrency(Decimal amount, String currencyIsoCode) {
        if (amount != null && currencyIsoCode != null) return amount.setScale(2).format() + ' ' + currencyIsoCode;
        return '';
    }

    @AuraEnabled
    public static Blob getPDFBlob(String strQuoteId, String quotePDFVFName) {
        PageReference pdfPage = new PageReference(quotePDFVFName);
        pdfPage.getParameters().put('recId', strQuoteId);
        Blob pdfContent;
        if (!test.isrunningtest()) pdfContent = pdfPage.getContent();
        else pdfContent = Blob.valueOf(EncodingUtil.urlEncode('abc', 'UTF-8'));
        return pdfContent;
    }

    // ── Inner classes ─────────────────────────────────────────────────────────

    public class LineItemView {
        public QuoteLineItem oli          { get; set; }
        public String        fmtListPrice      { get; set; }
        public String        fmtUnitPrice      { get; set; }
        public String        fmtUnitSalesPrice { get; set; }
        public String        fmtTotalPrice     { get; set; }
    }

    public class PdfWrapper {
        public Quote                  quote                  { get; set; }
        public List<QuoteLineItem>    listOLI                { get; set; }
        public List<LineItemView>     listOLIView            { get; set; }
        public List<FocItemView>      listFOC                { get; set; }
        public List<OptionalItemView> listOptional           { get; set; }
        public Decimal                exchangeRate           { get; set; }
        public Decimal                totalPriceInr          { get; set; }
        public Decimal                grandTotalInr          { get; set; }
        public Boolean                showInrEquivalent      { get; set; }
        public Map<Id, String>        cleanDescriptions      { get; set; }
        public Map<Id, String>        cleanSpecifications    { get; set; }
        public String                 ownerDesignation       { get; set; }
        public String                 ownerESignature        { get; set; }
        public String                 ownerName              { get; set; }
        public String                 ownerEmail             { get; set; }
        public String                 ownerPhone             { get; set; }
        public String                 grandTotalInWords      { get; set; }
        public String                 fmtTotalPrice          { get; set; }
        public String                 fmtTotalListPrice      { get; set; }
        public String                 fmtTotalCtUnitSalePrice{ get; set; }
        public String                 fmtTotalSalePrice      { get; set; }
        public String                 fmtGrandTotal          { get; set; }
        public String                 fmtGrandTotalInr       { get; set; }
        public String                 fmtCgst                { get; set; }
        public String                 fmtSgst                { get; set; }
        public String                 fmtIgst                { get; set; }
        public Boolean isTelangana { get; set; }
        // New: formatted additional values
        public String fmtIqoqValue { get; set; }
        public String fmtPqValue { get; set; }
        public String fmtAmcEnterValue { get; set; }
        public String amcMonthsLabel { get; set; }
        public Decimal amcMonthsValue { get; set; }
        public String fmtTransportationChargesValue { get; set; }
        public String fmtAdditionalWarrantyValue { get; set; }
        public String additionalWarrantyYearsLabel { get; set; }
        public Decimal additionalWarrantyYearsValue { get; set; }
        // Related Vendors (Principals) — for foreign-currency T&C
        public String principalNames        { get; set; }
        public String principalNameCountry  { get; set; }
        public String principalSupplierHtml { get; set; }
        public String principalBankDetails  { get; set; }
        // Resolved billing address (Quote field, falling back to Account when blank)
        public String addrStreet     { get; set; }
        public String addrCity       { get; set; }
        public String addrState      { get; set; }
        public String addrPostalCode { get; set; }
    }

    public class FocItemView {
        public String  productName      { get; set; }
        public String  productCode      { get; set; }
        public String  partNumber       { get; set; }
        public String  vendorName       { get; set; }
        public String  brand            { get; set; }
        public String  hsnSac           { get; set; }
        public String  productImageHtml { get; set; }
        public Decimal quantity         { get; set; }
        public Decimal valueInclGst     { get; set; }
        public Boolean inkarpFOC        { get; set; }
        public String  fmtValueInclGst  { get; set; }
        // New fields for FOC pricing breakdown
        public Decimal listPrice        { get; set; }
        public Decimal discount         { get; set; }
        public String  fmtListPrice     { get; set; }
        public String  fmtDiscount      { get; set; }
        // New: Unit Sales Price (Inkarp only)
        public Decimal unitSalesPrice   { get; set; }
        public String  fmtUnitSalesPrice{ get; set; }
    }

    public class OptionalItemView {
        public String  productName      { get; set; }
        public String  productCode      { get; set; }
        public String  partNumber       { get; set; }
        public String  vendorName       { get; set; }
        public String  hsnSac           { get; set; }
        public String  productImageHtml { get; set; }
        public Decimal quantity         { get; set; }
        public Decimal unitPrice        { get; set; }
        public Decimal totalValue       { get; set; }
        public String  brand            { get; set; }
        public Decimal discount         { get; set; }
        public Decimal unitSalesPrice   { get; set; }
        public Decimal totalPrice       { get; set; }
        public String  fmtUnitPrice     { get; set; }
        public String  fmtUnitSalesPrice{ get; set; }
        public String  fmtTotalPrice    { get; set; }
        public String fmtDiscount { get; set; }
    }

    // ── Safe converters ───────────────────────────────────────────────────────
    private static String  toStr(Object o)  { return (o == null) ? null : String.valueOf(o); }
    private static Object  toId(Object o)   { if (o == null) return null; String s = String.valueOf(o); return String.isBlank(s) ? null : (Object) s; }
    private static Decimal toDec(Object o)  { if (o == null) return null; if (o instanceof Decimal) return (Decimal)o; String s = String.valueOf(o); if (String.isBlank(s)) return null; try { return Decimal.valueOf(s); } catch (Exception e) { return null; } }
    private static Boolean toBool(Object o) { if (o == null) return false; if (o instanceof Boolean) return (Boolean)o; String s = String.valueOf(o); return 'true'.equalsIgnoreCase(s) || '1'.equals(s); }

    public class WrapperClass {
        @AuraEnabled public String message          { get; set; }
        @AuraEnabled public String contentDocumentId{ get; set; }
    }

    @AuraEnabled
    public static WrapperClass insertAttachment(String strQuoteId, Blob pdfBody, String pdfName) {
        WrapperClass wrap = new WrapperClass();
        try {
            List<ContentDocumentLink> lstConDocLink = [SELECT Id, ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :strQuoteId AND ContentDocument.FileType = 'PDF'];
            Quote objQuote = [SELECT Id, Name, Opportunity.Name FROM Quote WHERE Id = :strQuoteId];
            Integer size = lstConDocLink.size() + 1;
            ContentVersion cv = new ContentVersion(
                Title       = objQuote.Name + '_' + objQuote.Opportunity.Name + '_v' + size + '.pdf',
                PathOnClient= objQuote.Opportunity.Name + '_' + lstConDocLink.size() + '.pdf',
                VersionData = pdfBody
            );
            insert cv;
            Id conDocId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
            wrap.contentDocumentId = conDocId;
            ContentDocumentLink cdl = new ContentDocumentLink();
            cdl.LinkedEntityId  = strQuoteId;
            cdl.ContentDocumentId = conDocId;
            cdl.shareType       = 'V';
            insert cdl;
            wrap.message = objQuote.Name + '_' + objQuote.Opportunity.Name + '_v' + size + '.pdf';
        } catch (Exception ex) {
            wrap.message = 'Error: ' + ex.getMessage();
        }
        return wrap;
    }

    @AuraEnabled
    public static Quote getQuoteStatus(String quoteId) { return [SELECT Id FROM Quote WHERE Id = :quoteId]; }

    @AuraEnabled
    public static WrapperClass saveQuotePDF(String strQuoteId) {
        WrapperClass result = new WrapperClass();
        if (String.isNotBlank(strQuoteId)) {
            try {
                String quotePDFVFName = Label.Quote_PDF_VF_Name;
                Blob pdfContent = getPDFBlob(strQuoteId, quotePDFVFName);
                WrapperClass wrap = insertAttachment(strQuoteId, pdfContent, 'Quote PDFs');
                result.message = 'Quote PDF saved successfully.';
                result.contentDocumentId = wrap.contentDocumentId;
            } catch (Exception ex) {
                result.message = 'Error: ' + ex.getMessage();
            }
        }
        return result;
    }
    @AuraEnabled
    public static String getFileDownloadUrl(Id contentDocumentId) {
        ContentVersion cv = [
            SELECT Id FROM ContentVersion
            WHERE ContentDocumentId = :contentDocumentId
            ORDER BY VersionNumber DESC LIMIT 1
        ];

        List<ContentDistribution> existing = [
            SELECT Id, DistributionPublicUrl FROM ContentDistribution
            WHERE ContentVersionId = :cv.Id LIMIT 1
        ];

        if (!existing.isEmpty()) {
            return existing[0].DistributionPublicUrl;
        }

        ContentDistribution cd = new ContentDistribution();
        cd.Name = 'QuotePdf_' + contentDocumentId;
        cd.ContentVersionId = cv.Id;
        cd.PreferencesAllowViewInBrowser = true;
        cd.PreferencesAllowOriginalDownload = true;
        cd.PreferencesNotifyOnVisit = false;
        insert cd;

        return [SELECT DistributionPublicUrl FROM ContentDistribution WHERE Id = :cd.Id].DistributionPublicUrl;
    }
}