public class OrderChecklistPdf {
    public Order Order { get; set; }
    public List<OrderItem> OrderItems { get; set; }
    public List<Free_Of_Cost_Supplies__c> OrderItem2 { get; set; }
    public List<OrderItem> OrderItem3 { get; set; }
    public String currentFinancialYear { get; set; }
    public Double costofFOC { get; set; }
    public String ordId;

    // Constructor
    public OrderChecklistPdf() {
        String ordId = ApexPages.currentPage().getParameters().get('recId');       
        
        // Query for the Order details
        List<Order> orders = [SELECT Id,GrandTotal__c, Name, OrderNumber, PoDate, PoNumber, Account.Name, Account.Account_Type__c, EffectiveDate, Status, 
                              TotalAmount, Quote.Contact.Name, Quote.Contact.Department, Quote.Subtotal, 
                              Owner.Name, Quote.Name, BillToContact.Name, ShipToContact.Name, BillingAddress, ShippingAddress, SWIFT_CODE__c, Sub_Total__c, Grand_Total__c,
                              ShippingCity, ShippingCountry, ShippingCountryCode, ShippingPostalCode, ShippingState, Quote.Contact.Email,
                              Quote.Contact.Phone, Quote.Total_GST__c, Quote.Contact.MobilePhone,
                              ShippingStreet, BillingStreet, BillingCity, BillingStateCode, BillingState, BillingCountry, BillingPostalCode,
                              PO_Reference__c, PO_Date__c, Quote_Reference__c, EMD_Submitted__c, Value_of_EMD__c, DD_No__c, Date_of_DD__c, EMD_Collection_target_date__c,
                              BG_submitted__c, BG_Value__c, BG_Collection_target_date__c, IEC_Code__c, End_User_Name__c, End_User_Department__c, End_User_Email__c,
                              End_User_Contact_Number__c, Contact_person_Name__c, Contact_person_Department__c, Contact_person_Email__c, Contact_person_Contact__c,
                              INR_Equivalent__c, Qty__c, Measure_of_Qty__c, Unit_Price__c, GST__c, Total_Price__c, FOB_Charges__c, CIF_Charges__c, Checklist_Reference__c,
                              Customs_Duty_Charges__c, Clearance_Charges__c, Transporation_Charges__c, PO_Terms__c, Freight_Forwarder_Name__c, Quote.IQ_OQ__c, Quote.Cost_of_IQ_OQ__c, Quote.Additional_AMC_After_Warranty_Period__c, Quote.Additional_Warranty_Terms_Value__c, Quote.Transportation_Charges_Value__c, Quote.Enter_ValueIQOQ__c, Quote.AMC__c, Quote.Enter_No_of_Years__c, Quote.Enter_ValueAMC__c,
                              Freight_Forwarder_Contact_Name__c, Freight_Forwarder_Address__c, Freight_Forwarder_Contact_Email_ID__c, Freight_Forwarder_Contact_Number__c,
                              Port_of_Destination__c, Insurance__c, Mode_of_Shipment__c,  Email_ID__c, EPCG_Licence__c, End_User_Certificate__c,
                              List_of_Shipping_Documents__c, Special_Request__c, Commission_Payable__c, Commission_Amount__c, Bank_Name__c, Branch_Name__c, Account_Number__c, Type_of_Order__c,
                              IFSC_Code__c, Account_Holder_Name__c, BankAddress__c, PAN_Number__c, PAN_Copy__c, Installation_costs__c, Additional_Warranty__c, Branch__c, AMC_Duration__c,
                              Warranty_Cost__c, AMC_offered_to_the_customer__c, AMC_Cost__c, PBG__c, Value_of_PBG__c, Period_of_PBG__c, Cost_of_PBG__c, Summary__c,
                              Cost_Of_IQ_OQ__c, Expected_Delivery_Date__c, Additional_Warranty_Duration__c,
                              Overall_Expenses__c, Delivery_Scheduled__c, Region__c, Order_To__c, Ship_to_GST__c,
                              Bill_to_GST__c, Copy_of_the_PAN_Attached__c, Sales_Customer_Service_Personnel_Incharg__c, Is_IQ_OQ_in_our_scope__c,
                              Other_Payment_Terms__c, TotalPrice__c, Bank_Name_PO__c, Account_Number_PO__c, Payment_Terms__c,
                              IFSC_Code_PO__c, Branch_Name_PO__c, Unit_Sales_Price__c, Swift_Code_PO__c, Bank_Address_PO__c, Banker_EmailID_PO__c, CADTerms__c, FreeOfCostSupplyIncluded__c, Order_Currency__c,
                              CurrencyIsoCode
                              FROM Order WHERE Id = :ordId];
        
        if (!orders.isEmpty()) {
            Order = orders[0];

            // Query for Order Items
            OrderItems = [SELECT Id, Product2.Name, Description, Product2.Part_Number__c, Product2.Description, Product2.Product_Specifications__c,
                          Vendor_Quote_Status__c, Product2.ProductCode, Quantity, UnitPrice, Product2.GST__c, CurrencyIsoCode,
                          Discount__c, SubTotal__c, Total_Price__c, TotalPrice, CreatedDate, Product2.Vendor_Name__c, OrderItemNumber 
                          FROM OrderItem WHERE OrderId = :ordId 
                          ORDER BY OrderItemNumber];

            // Query for Free Of Cost Supplies
            // WHERE Sales_Order__c = :ordId
            OrderItem2 = [SELECT Id, Quantity__c, Value__c, Vendor_Quote_Attached_Status__c, Description__c, Name, Brand__c, Inkarp_FOC__c, Product__r.Name, Product__r.Part_Number__c
                          FROM Free_Of_Cost_Supplies__c WHERE Sales_Order__c = :ordId];

            // Calculate the cost of Free Of Cost supplies
            Double addedValues = 0;
            for (Free_Of_Cost_Supplies__c foc : OrderItem2) {
                if (foc.Value__c != null) {
                    addedValues += foc.Value__c;
                }
            }
            costofFOC = addedValues;

            // Filter and sort items with non-negative unit price
            OrderItem3 = getHasZeroUnitPrice3();
        }

        // Get the current financial year
        currentFinancialYear = getCurrentFinancialYear();
    }

    // Method to get the current financial year
    public String getCurrentFinancialYear() {
        Integer currentYear = System.today().year();
        Integer startYear = (currentYear - 1); 
        return startYear + '-' + String.valueOf(currentYear).substring(2, 4);
    }

    // Method to return all Order Items
    public List<OrderItem> getOrderItems() {
        return OrderItems;
    }

    // Method to get Order Items with zero unit price
    public List<OrderItem> getHasZeroUnitPrice() {
        List<OrderItem> newOrder2 = new List<OrderItem>();
        for (OrderItem item : OrderItems) {
            if (item.UnitPrice == 0) {
                newOrder2.add(item);
            }
        }
        return sortByOrderItemNumber(newOrder2);
    }

    // Method to get Order Items with non-negative unit price
    public List<OrderItem> getHasZeroUnitPrice3() {
        List<OrderItem> newOrder3 = new List<OrderItem>();
        for (OrderItem item : OrderItems) {
            if (item.UnitPrice >= 0) {
                newOrder3.add(item);
            }
        }
        return sortByOrderItemNumber(newOrder3);
    }

    // Helper method to sort Order Items by OrderItemNumber
    public List<OrderItem> sortByOrderItemNumber(List<OrderItem> items) {
        items.sort(new OrderItemComparator());
        return items;
    }

    // Inner class for Comparator logic
    public class OrderItemComparator implements System.Comparator<OrderItem> {
    public Integer compare(OrderItem item1, OrderItem item2) {
        // Use 2147483647 to represent the maximum integer value for null OrderItemNumber
        Integer item1OrderItemNumber = (item1.OrderItemNumber == null) ? 2147483647 : Integer.valueOf(item1.OrderItemNumber);
        Integer item2OrderItemNumber = (item2.OrderItemNumber == null) ? 2147483647 : Integer.valueOf(item2.OrderItemNumber);


        // Compare the two OrderItemNumbers
        if (item1OrderItemNumber == item2OrderItemNumber) {
            return 0;
        }
        else if (item1OrderItemNumber < item2OrderItemNumber) {
            return -1;
        } 
         else {
            return 1;
        }
    }
}


    public Double overallExpenses {
        get {
            if (Order == null) return 0;

            Double iqoq = (Order.Cost_Of_IQ_OQ__c != null && Order.Cost_Of_IQ_OQ__c > 0)
                ? Order.Cost_Of_IQ_OQ__c
                : (Order.Quote?.Enter_ValueIQOQ__c != null ? Order.Quote.Enter_ValueIQOQ__c : 0);

            Double commission = Order.Commission_Amount__c != null ? Order.Commission_Amount__c : 0;

            Double installation = Order.Installation_costs__c != null ? Order.Installation_costs__c : 0;

            Double warranty = 0;
            Boolean showWarranty = Order.Additional_Warranty__c == 'Yes'
                || (Order.Quote?.Additional_Warranty_Terms_Value__c != null && Order.Quote.Additional_Warranty_Terms_Value__c > 0);
            if (showWarranty) {
                warranty = (Order.Quote?.Additional_Warranty_Terms_Value__c != null && Order.Quote.Additional_Warranty_Terms_Value__c > 0)
                    ? Order.Quote.Additional_Warranty_Terms_Value__c
                    : (Order.Warranty_Cost__c != null ? Order.Warranty_Cost__c : 0);
            }

            Double amc = 0;
            Boolean showAmc = Order.AMC_offered_to_the_customer__c == 'Yes'
                || (Order.Quote?.Enter_ValueAMC__c != null && Order.Quote.Enter_ValueAMC__c > 0)
                || (Order.Quote?.AMC__c != null && Order.Quote.AMC__c > 0);
            if (showAmc) {
                amc = (Order.Quote?.Enter_ValueAMC__c != null && Order.Quote.Enter_ValueAMC__c > 0)
                    ? Order.Quote.Enter_ValueAMC__c
                    : (Order.AMC_Cost__c != null ? Order.AMC_Cost__c : 0);
            }

            Double pbg = 0;
            Double transport = 0;
            if (Order.PBG__c == 'Yes') {
                pbg = Order.Cost_of_PBG__c != null ? Order.Cost_of_PBG__c : 0;
                transport = Order.Transporation_Charges__c != null ? Order.Transporation_Charges__c : 0;
            }

            return iqoq + commission + installation + warranty + amc + pbg + transport;
        }
    }

    // Method to get PDF Blob for the given Sales Order
    @AuraEnabled
    public static Blob getPDFBlob(String SalesorderId, String quotePDFVFName) {
        PageReference pdfPage = new PageReference(quotePDFVFName);
        pdfPage.getParameters().put('recId', SalesorderId);
        Blob pdfContent;
        if (!Test.isRunningTest()) {
            pdfContent = pdfPage.getContent();
        } else {
            pdfContent = Blob.valueOf(EncodingUtil.urlEncode('abc', 'UTF-8'));
        }
        return pdfContent;
    }

    // Wrapper class for inserting attachment
    public class WrapperClass {
        @AuraEnabled
        public String message { get; set; }
        @AuraEnabled
        public String contentDocumentId { get; set; }
    }

    // Insert attachment as PDF to the Sales Order
   @AuraEnabled
public static WrapperClass insertAttachment(String SalesorderId) {
    WrapperClass wrap = new WrapperClass();
    try {
        Order ord = [SELECT Id, OrderNumber, Checklist_Reference__c FROM Order WHERE Id = :SalesorderId];
        String dateStr = System.today().format();
        String checklistRef = String.isNotBlank(ord.Checklist_Reference__c) ? ord.Checklist_Reference__c : ord.OrderNumber;
        String fileName = checklistRef + '_' + dateStr;

        List<ContentDocumentLink> existing = [
            SELECT ContentDocumentId FROM ContentDocumentLink
            WHERE LinkedEntityId = :SalesorderId
            AND ContentDocument.Title = :fileName
            LIMIT 1
        ];

        if (!existing.isEmpty()) {
            wrap.message = 'PDF already saved for today: ' + fileName;
            wrap.contentDocumentId = existing[0].ContentDocumentId;
            return wrap;
        }

        String salesOrderPDFVFName = Label.Order_Check_List;
        Blob pdfContent = getPDFBlob(SalesorderId, salesOrderPDFVFName);

        if (pdfContent == null) {
            wrap.message = 'PDF generation is not supported in this context. The PDF is displayed in the preview above.';
            return wrap;
        }

        ContentVersion content = new ContentVersion();
        content.Title = fileName;
        content.PathOnClient = fileName + '.pdf';
        content.VersionData = pdfContent;
        content.IsMajorVersion = true;
        insert content;

        Id conDocId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :content.Id LIMIT 1].ContentDocumentId;

        ContentDocumentLink cdl = new ContentDocumentLink();
        cdl.ContentDocumentId = conDocId;
        cdl.LinkedEntityId = SalesorderId;
        cdl.ShareType = 'V';
        cdl.Visibility = 'AllUsers';
        insert cdl;

        wrap.message = 'PDF saved successfully: ' + fileName;
        wrap.contentDocumentId = conDocId;
    } catch (Exception ex) {
        wrap.message = ex.getMessage();
    }
    return wrap;
}
@AuraEnabled
public static String getFileDownloadUrl(Id contentDocumentId) {
    ContentVersion cv = [
        SELECT Id FROM ContentVersion
        WHERE ContentDocumentId = :contentDocumentId
        ORDER BY VersionNumber DESC LIMIT 1
    ];

    List<ContentDistribution> existing = [
        SELECT Id, DistributionPublicUrl FROM ContentDistribution
        WHERE ContentVersionId = :cv.Id LIMIT 1
    ];

    if (!existing.isEmpty()) {
        return existing[0].DistributionPublicUrl;
    }

    ContentDistribution cd = new ContentDistribution();
    cd.Name = 'OrderChecklistPdf_' + contentDocumentId;
    cd.ContentVersionId = cv.Id;
    cd.PreferencesAllowViewInBrowser = true;
    cd.PreferencesAllowOriginalDownload = true;
    cd.PreferencesNotifyOnVisit = false;
    insert cd;

    return [SELECT DistributionPublicUrl FROM ContentDistribution WHERE Id = :cd.Id].DistributionPublicUrl;
}
}