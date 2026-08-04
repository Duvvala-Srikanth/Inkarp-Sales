public with sharing class OrderItemController {
    
    @AuraEnabled(cacheable=true)
    public static List<OrderItem> getOrderItems(Id orderId) {
        return [
            SELECT Id, Invoice_Number__c, Invoice_Dates__c, Product_Name__c, Product_Code__c, Product_Part_No__c, Quantity,
                   Payment_Status__c, Inventory_Status__c, Material_Status__c, Shipment_Tracking_URL__c, Tentative_Shipment_Date__c,
                   Dispatch_Status__c, Installation_Status__c, SO_Number__c, Order_OC_Number__c, Plan_for_Billing__c, Pending_Reason__c,
                    Vendor__c, Planned_Billed_Quantity__c, Pending_Quantity__c, INR_Value__c, Pending_Amount__c
                   
            FROM OrderItem
            WHERE OrderId = :orderId
        ];
    }

    @AuraEnabled
    public static void updateStatuses(List<OrderItem> itemsToUpdate) {
        List<OrderItem> itemsToUpdateFinal = new List<OrderItem>();

        for (OrderItem item : itemsToUpdate) {
            OrderItem updatedItem = new OrderItem(Id = item.Id);

            if (item.Inventory_Status__c != null)
                updatedItem.Inventory_Status__c = item.Inventory_Status__c;


			if (item.Tentative_Shipment_Date__c != null)
                updatedItem.Tentative_Shipment_Date__c = item.Tentative_Shipment_Date__c;

            if (item.Payment_Status__c != null)
                updatedItem.Payment_Status__c = item.Payment_Status__c;

            if (item.Material_Status__c != null)
                updatedItem.Material_Status__c = item.Material_Status__c;

            if (item.Dispatch_Status__c != null)
                updatedItem.Dispatch_Status__c = item.Dispatch_Status__c;

            if (item.Installation_Status__c != null)
                updatedItem.Installation_Status__c = item.Installation_Status__c;

            if (item.SO_Number__c != null)
                updatedItem.SO_Number__c = item.SO_Number__c;

            if (item.Invoice_Number__c != null)
                updatedItem.Invoice_Number__c = item.Invoice_Number__c;

            if (item.Invoice_Dates__c != null)
                updatedItem.Invoice_Dates__c = item.Invoice_Dates__c;

            if (item.Order_OC_Number__c != null)
                updatedItem.Order_OC_Number__c = item.Order_OC_Number__c;

            if (item.Plan_for_Billing__c != null)
                updatedItem.Plan_for_Billing__c = item.Plan_for_Billing__c;

            if (item.Pending_Quantity__c != null)
                updatedItem.Pending_Quantity__c = item.Pending_Quantity__c;

            if (item.Vendor__c != null)
                updatedItem.Vendor__c = item.Vendor__c;
                
            if (item.Pending_Reason__c != null)
                updatedItem.Pending_Reason__c = item.Pending_Reason__c;
                
            if (item.Pending_Amount__c != null)
                updatedItem.Pending_Amount__c = item.Pending_Amount__c;

            itemsToUpdateFinal.add(updatedItem);
        }

        update itemsToUpdateFinal;
    }

    @AuraEnabled(cacheable=true)
    public static Boolean checkEditAccess() {
        List<PermissionSetAssignment> psa = [
            SELECT Id FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId()
            AND PermissionSet.Name = 'OrderItem_Edit_Access'
            LIMIT 1
        ];
        return !psa.isEmpty();
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, List<String>> getPicklistValues() {
        Map<String, List<String>> picklists = new Map<String, List<String>>();

        picklists.put('Inventory_Status__c', getValues('OrderItem', 'Inventory_Status__c'));
        picklists.put('Payment_Status__c', getValues('OrderItem', 'Payment_Status__c'));
        picklists.put('Material_Status__c', getValues('OrderItem', 'Material_Status__c'));
        picklists.put('Dispatch_Status__c', getValues('OrderItem', 'Dispatch_Status__c'));
        picklists.put('Installation_Status__c', getValues('OrderItem', 'Installation_Status__c'));
        picklists.put('Plan_for_Billing__c', getValues('OrderItem', 'Plan_for_Billing__c'));
        picklists.put('Pending_Reason__c', getValues('OrderItem', 'Pending_Reason__c'));

        return picklists;
    }

    private static List<String> getValues(String sObjectType, String fieldName) {
        List<String> values = new List<String>();
        Schema.DescribeFieldResult fieldResult = Schema.getGlobalDescribe()
            .get(sObjectType)
            .getDescribe()
            .fields.getMap().get(fieldName)
            .getDescribe();

        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            values.add(entry.getLabel());
        }
        return values;
    }

}