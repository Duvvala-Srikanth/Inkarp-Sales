public with sharing class LeadEstimatePDFController {
 
    public String  leadSalutation { get; private set; }
    public String  leadName       { get; private set; }
    public String  leadCompany    { get; private set; }
    public String  leadTitle      { get; private set; }
    public String  leadDepartment { get; private set; }
    public String  leadEmail      { get; private set; }
    public String  leadPhone      { get; private set; }
    // ── Address fields ──────────────────────────────────────────────────────
    public String  leadStreet     { get; private set; }
    public String  leadCity       { get; private set; }
    public String  leadState      { get; private set; }
    public String  leadPostalCode { get; private set; }
    public String  leadCountry    { get; private set; }
    // ── Financials ──────────────────────────────────────────────────────────
    public String  currencyCode   { get; private set; }
    public String  formattedDate  { get; private set; }
    public Decimal subTotal       { get; private set; }
    public Decimal gstRate        { get; private set; }
    public Decimal totalGSTAmount { get; private set; }
    public Decimal grandTotal     { get; private set; }
    public List<LineItemWrapper> lineItems { get; private set; }
    public String  fmtSubTotal       { get; private set; }
    public String  fmtTotalGSTAmount { get; private set; }
    public String  fmtGrandTotal     { get; private set; }

    public class LineItemWrapper {
        public String  productCode          { get; set; }
        public String  productName          { get; set; }
        // INR values (always populated)
        public Decimal unitPrice            { get; set; }
        public Integer quantity             { get; set; }
        public Decimal lineTotal            { get; set; }
        public String  fmtUnitPrice         { get; set; }
        public String  fmtLineTotal         { get; set; }
        // Original-currency values (populated only when currency != INR)
        public Boolean isConverted          { get; set; }
        public String  originalCurrencyCode { get; set; }
        public Decimal originalUnitPrice    { get; set; }
        public Decimal originalLineTotal    { get; set; }
        // GST
        public Decimal gstRate              { get; set; }
    }

    private static String inr(Decimal val) {
        if (val == null) return '0.00';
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
 
    public LeadEstimatePDFController() {
        lineItems     = new List<LineItemWrapper>();
        subTotal      = 0;
        gstRate       = 0;
        totalGSTAmount = 0;
        grandTotal    = 0;
        currencyCode  = 'INR';
        formattedDate = Date.today().format();
 
        String leadId = ApexPages.currentPage().getParameters().get('leadId');
        if (String.isBlank(leadId)) return;
 
        List<Lead> leads = [
            SELECT FirstName, LastName, Salutation, Company, Title,
                   Department__c, Email, MobilePhone,
                   Street, City, State, PostalCode, Country,
                   Estimate_Json__c
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];
        if (leads.isEmpty()) return;
 
        Lead l         = leads[0];
        leadSalutation = l.Salutation;
        leadName       = (l.FirstName != null ? l.FirstName + ' ' : '') + l.LastName;
        leadCompany    = l.Company;
        leadTitle      = l.Title;
        leadDepartment = l.Department__c;
        leadEmail      = l.Email;
        leadPhone      = l.MobilePhone;
        leadStreet     = l.Street;
        leadCity       = l.City;
        leadState      = l.State;
        leadPostalCode = l.PostalCode;
        leadCountry    = l.Country;
 
        if (String.isBlank(l.Estimate_Json__c)) return;
 
        // ── Build conversion-rate map from Salesforce CurrencyType ──────────
        Map<String, Decimal> rateMap = new Map<String, Decimal>();
        for (CurrencyType ct : [
            SELECT IsoCode, ConversionRate
            FROM CurrencyType
            WHERE IsActive = true
        ]) {
            rateMap.put(ct.IsoCode, ct.ConversionRate);
        }
        Decimal inrRate = rateMap.containsKey('INR') ? rateMap.get('INR') : 1;
 
        try {
            List<Object> rawItems = (List<Object>) JSON.deserializeUntyped(l.Estimate_Json__c);
 
            for (Object obj : rawItems) {
                Map<String, Object> item = (Map<String, Object>) obj;
 
                LineItemWrapper w = new LineItemWrapper();
                w.productCode = (String)  item.get('productCode');
                w.productName = (String)  item.get('productName');
                w.quantity    = Integer.valueOf(item.get('quantity'));
                w.gstRate     = item.get('gstRate') != null
                                ? Decimal.valueOf(String.valueOf(item.get('gstRate')))
                                : 0;
 
                Decimal rawPrice = Decimal.valueOf(String.valueOf(item.get('unitPrice')));
                String  itemCcy  = item.get('currencyCode') != null
                                   ? (String) item.get('currencyCode')
                                   : 'INR';
 
                w.isConverted = (itemCcy != 'INR');
 
                if (w.isConverted) {
                    w.originalCurrencyCode = itemCcy;
                    w.originalUnitPrice    = rawPrice.setScale(2, RoundingMode.HALF_UP);
                    w.originalLineTotal    = (rawPrice * w.quantity).setScale(2, RoundingMode.HALF_UP);
 
                    Decimal itemRate = rateMap.containsKey(itemCcy) ? rateMap.get(itemCcy) : 1;
                    Decimal inrPrice = (rawPrice * inrRate / itemRate).setScale(2, RoundingMode.HALF_UP);
                    w.unitPrice = inrPrice;
                    w.lineTotal = (inrPrice * w.quantity).setScale(2, RoundingMode.HALF_UP);
                } else {
                    w.originalCurrencyCode = null;
                    w.originalUnitPrice    = null;
                    w.originalLineTotal    = null;
                    w.unitPrice = rawPrice.setScale(2, RoundingMode.HALF_UP);
                    w.lineTotal = (rawPrice * w.quantity).setScale(2, RoundingMode.HALF_UP);
                }
 
                w.fmtUnitPrice  = inr(w.unitPrice);
                w.fmtLineTotal  = inr(w.lineTotal);
                subTotal += w.lineTotal;
                lineItems.add(w);
            }
 
            subTotal = subTotal.setScale(2, RoundingMode.HALF_UP);
 
            // ── Derive GST from first line item that has a rate set ──────────
            for (LineItemWrapper w : lineItems) {
                if (w.gstRate != null && w.gstRate > 0) {
                    gstRate = w.gstRate;
                    break;
                }
            }

            totalGSTAmount   = (subTotal * gstRate / 100).setScale(2, RoundingMode.HALF_UP);
            grandTotal       = (subTotal + totalGSTAmount).setScale(2, RoundingMode.HALF_UP);
            fmtSubTotal      = inr(subTotal);
            fmtTotalGSTAmount = inr(totalGSTAmount);
            fmtGrandTotal    = inr(grandTotal);
 
        } catch (Exception e) {
            // Silently fail — PDF renders with empty table if JSON is malformed
        }
    }
}