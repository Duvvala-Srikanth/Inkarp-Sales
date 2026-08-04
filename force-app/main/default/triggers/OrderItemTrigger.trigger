trigger OrderItemTrigger on OrderItem (before insert, before update) {
    for (OrderItem item : Trigger.new) {
        if (item.Ex_Rate__c != null && item.Total_Price__c != null) {
            item.INR_Value__c = item.Ex_Rate__c * item.Total_Price__c;
        }
    }
}