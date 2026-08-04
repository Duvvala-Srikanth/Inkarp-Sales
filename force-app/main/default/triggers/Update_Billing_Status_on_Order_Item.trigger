trigger Update_Billing_Status_on_Order_Item on OrderItem (after insert, after update) {
    List<OrderItem> itemsToUpdate = new List<OrderItem>();

    for (OrderItem oi : Trigger.new) {
        // Check if Dispatch_Status__c is set
        if (oi.Dispatch_Status__c != null) {
            // Determine the correct billing status
            String newBillingStatus = oi.Dispatch_Status__c == 'Fully Dispatched' ? 'Billed' : 'Unbilled';

            // Only update if the billing status needs to change
            if (oi.Billing_Status__c != newBillingStatus) {
                itemsToUpdate.add(new OrderItem(
                    Id = oi.Id,
                    Billing_Status__c = newBillingStatus
                ));
            }
        }
    }

    // Perform update if needed
    if (!itemsToUpdate.isEmpty()) {
        update itemsToUpdate;
    }
}