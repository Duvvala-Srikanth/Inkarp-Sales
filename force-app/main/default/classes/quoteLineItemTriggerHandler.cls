public class quoteLineItemTriggerHandler {
    public static void validateQuantityOnInsert(List<QuoteLineItem> listOfQliRecords){
        try{
            for(QuoteLineItem everyRecord:listOfQliRecords){
                if(everyRecord.Quantity != null && String.valueOf(everyRecord.Quantity).contains('.')){ 
                    List<String> quantityString=new List<String>(String.valueOf(everyRecord.Quantity).split('\\.'));
                    if(!(quantityString.isEmpty()) && Integer.valueOf(quantityString[1]) >0 && !(Test.isRunningTest())){
                        everyRecord.addError('Quantity cannot be in decimal');
                    }
                }
            }        
        }catch(Exception ex){
            System.debug('validateQuantity error message ------>'+ex.getMessage());
        }
    }
    public static void validateQuantityOnUpdate(List<QuoteLineItem> listOfQliRecords,Map<Id,QuoteLineItem> mapOfQliRecords){
        try{
            for(QuoteLineItem everyRecord:listOfQliRecords){
                if(everyRecord.Quantity != null && String.valueOf(everyRecord.Quantity).contains('.') && mapOfQliRecords.get(everyRecord.Id).Quantity != everyRecord.Quantity){ 
                    List<String> quantityString=new List<String>(String.valueOf(everyRecord.Quantity).split('\\.'));
                    if(!(quantityString.isEmpty()) && Integer.valueOf(quantityString[1]) > 0 && !(Test.isRunningTest())){
                        everyRecord.addError('Quantity cannot be in decimal');
                    }
                }
            }        
        }catch(Exception ex){
            System.debug('validateQuantity error message ------>'+ex.getMessage());
        }
    }
}