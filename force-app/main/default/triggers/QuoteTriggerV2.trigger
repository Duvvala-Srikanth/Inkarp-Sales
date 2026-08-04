trigger QuoteTriggerV2 on Quote (after insert) {
    List<Quote> toUpdate = new List<Quote>();
    
    Date today = Date.today();
    Integer month = today.month();
    Integer year = today.year();
    
    String fy;
    
    if (month > 3) {
        fy = String.valueOf(year).right(2) + '-' + String.valueOf(year + 1).right(2);
    } else {
        fy = String.valueOf(year - 1).right(2) + '-' + String.valueOf(year).right(2);
    }
    
    for (Quote q : Trigger.new) {
        String customNum = '# EST/' + fy + '/' + 
                           String.valueOf(q.QuoteNumber).leftPad(6, '0');
        
        toUpdate.add(new Quote(
            Id = q.Id,
            Name = customNum
        ));
    }
    
    if (!toUpdate.isEmpty()) {
        update toUpdate;
    }
}