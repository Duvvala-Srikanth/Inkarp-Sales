trigger QuoteItemTrigger on QuoteLineItem (before insert, before update) {
    for (QuoteLineItem item : Trigger.new) {
        if (item.Exchange_Rate__c != null && item.TotalPrice != null) {
            item.Converted_INR__c = item.Exchange_Rate__c * item.TotalPrice ;
        }
    } 
}