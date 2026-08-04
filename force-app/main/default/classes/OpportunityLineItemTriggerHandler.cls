public class OpportunityLineItemTriggerHandler {
    public static void validateQuantityOnInsert(List<OpportunityLineItem> listOfOliRecords){
        for(OpportunityLineItem everyRecord : listOfOliRecords){
            if(everyRecord.Quantity != null){
                Decimal qty = everyRecord.Quantity;
                if(qty != Math.floor(qty)){
                    everyRecord.addError('Quantity cannot be in decimal');
                }
            }
        }
    }
    public static void validateQuantityOnUpdate(List<OpportunityLineItem> listOfOliRecords, Map<Id,OpportunityLineItem> mapOfOliRecords){
        for(OpportunityLineItem everyRecord : listOfOliRecords){
            if(everyRecord.Quantity != null && mapOfOliRecords.get(everyRecord.Id).Quantity != everyRecord.Quantity){
                Decimal qty = everyRecord.Quantity;
                if(qty != Math.floor(qty)){
                    everyRecord.addError('Quantity cannot be in decimal');
                }
            }
        }
    }
}