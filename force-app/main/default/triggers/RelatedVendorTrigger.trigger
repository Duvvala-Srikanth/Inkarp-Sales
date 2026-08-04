trigger RelatedVendorTrigger on Related_Vendor__c (after insert, after update, after delete) {
    RelatedVendorTriggerHandler.handle();
}