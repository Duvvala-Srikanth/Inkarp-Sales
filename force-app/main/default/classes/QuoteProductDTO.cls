public with sharing class QuoteProductDTO {
    public class ProductRowDTO {
        @AuraEnabled public Id pricebookEntryId;
        @AuraEnabled public String productName;
        @AuraEnabled public String productCode;
        @AuraEnabled public Decimal unitPrice;
        @AuraEnabled public String currencyIsoCode;

        // Additional display columns for standard-like UI (if available on Product2)
        @AuraEnabled public String partNumber;
        @AuraEnabled public String vendorName;
        @AuraEnabled public String vendorPrincipalName;
        @AuraEnabled public String productCategory;
        @AuraEnabled public String productSubCategory;

        // Convenience alias for list price display (usually same as UnitPrice on PBE)
        @AuraEnabled public Decimal listPrice;
        @AuraEnabled public Decimal maximumDiscountAllowed;
    }

    public class SelectionDTO {
        @AuraEnabled public Id pricebookEntryId;
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public Decimal listPrice;
        @AuraEnabled public Decimal unitPriceOverride;
        @AuraEnabled public Boolean isFOC;
        @AuraEnabled public Boolean isOptional;
        @AuraEnabled public Boolean listPriceEdited; // true only when UI Std List Price was edited
        // Fallback identifiers when PBE Id is missing
        @AuraEnabled public Decimal discount;
        @AuraEnabled public String productCode;
        @AuraEnabled public String productName;
        @AuraEnabled public String approvalComments;
    }

    // Free Of Cost (FOC) buffered item from UI (created on Finish only)
    public class FocItemDTO {
        @AuraEnabled public Boolean inkarpFOC;     // true = Inkarp, false = Third-Party
        @AuraEnabled public Id productId;          // required when inkarpFOC = true
        @AuraEnabled public String brand;          // legacy (third-party only) - no longer rendered
        @AuraEnabled public String description;    // legacy (third-party only) - no longer rendered
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public Decimal valueInclGst;  // maps to Value__c (total) = unitSalesPrice * qty
        // New pricing fields for Inkarp FOC
        @AuraEnabled public Decimal focListPrice;       // maps to FOC_List_Price__c
        @AuraEnabled public Decimal focDiscount;        // maps to FOC_Discount__c (percent)
        @AuraEnabled public Decimal focUnitSalesPrice;  // derived or user-entered, used to compute Value__c
        @AuraEnabled public String fileName;
        @AuraEnabled public String fileBase64;
        @AuraEnabled public Id existingFocId;      // for edit mode
        @AuraEnabled public Boolean includeInQuote;
        @AuraEnabled public String thirdPartyProductName;
    }

    // Optional Product buffered item from UI (display-only; not included in totals)
    public class OptionalItemDTO {
        @AuraEnabled public Id pricebookEntryId;   // used to resolve Product2Id
        @AuraEnabled public Id productId;          // will be resolved on server from PBE if not provided
        @AuraEnabled public String productName;    // fallback display
        @AuraEnabled public String productCode;    // fallback display
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public Decimal unitPrice;
        @AuraEnabled public String brand;          // legacy - no longer rendered
        @AuraEnabled public String description;    // legacy - no longer rendered
        @AuraEnabled public Boolean includeInQuote;
    }

    public class QuoteFileDTO {
    @AuraEnabled public String fileName;
    @AuraEnabled public String fileBase64;
}

    public class UpsertResult {
        @AuraEnabled public Id quoteId;
        @AuraEnabled public List<Id> quoteLineItemIds;
        @AuraEnabled public List<Id> opportunityLineItemIds;
        @AuraEnabled public List<Id> focRecordIds;
        @AuraEnabled public String message;
        // Diagnostics
        @AuraEnabled public Integer receivedSelectionCount;
        @AuraEnabled public Integer builtQuoteLineCount;
        @AuraEnabled public Integer builtOpportunityLineCount;
    }
}