public class orderCheckListCtr {
    @AuraEnabled(cacheable=true)
    public static getDataWrapper getData(String recordId,String boqSectionTableFieldSetApiName,String orderProductObjectApiName){
        getDataWrapper responseWrapper=new getDataWrapper();
        lightningResponse response =new lightningResponse();
        try{
            response.isSuccess=true;
            list<Order> listOfOrder=[SELECT Id, Name, OrderNumber,PoDate,PoNumber, Account.Name,Account.Account_Type__c, EffectiveDate, Status, TotalAmount, Owner.Name, BillToContact.Name, ShipToContact.Name, BillingAddress, ShippingAddress,
             SubTotal__c,Discount__c,TotalPrice__c,Total_GST__c,GrandTotal__c,ShippingCity, ShippingCountry, ShippingCountryCode, ShippingPostalCode, ShippingState,Grand_Total__c,ShippingStreet, BillingStreet, BillingCity, BillingStateCode, BillingState, BillingCountry, BillingPostalCode,
             PO_Reference__c,Quote_Reference__c,EMD_Submitted__c,Value_of_EMD__c,DD_No__c,Date_of_DD__c,EMD_Collection_target_date__c,BG_submitted__c,BG_Value__c,BG_Collection_target_date__c,IEC_Code__c,End_User_Name__c,End_User_Department__c,End_User_Email__c,
             End_User_Contact_Number__c,Contact_person_Name__c,Contact_person_Department__c,Contact_person_Email__c,Contact_person_Contact__c,INR_Equivalent__c,Qty__c,Measure_of_Qty__c,Unit_Price__c,GST__c,FOB_Charges__c,CIF_Charges__c,Checklist_Reference__c,
             Customs_Duty_Charges__c,Clearance_Charges__c,Transporation_Charges__c,PO_Terms__c,Freight_Forwarder_Name__c,Freight_Forwarder_Contact_Name__c, Freight_Forwarder_Address__c,Freight_Forwarder_Contact_Email_ID__c,Freight_Forwarder_Contact_Number__c,
             Port_of_Destination__c,Insurance__c,Mode_of_Shipment__c,Payment_Terms__c,Email_ID__c,EPCG_Licence__c,End_User_Certificate__c,List_of_Shipping_Documents__c,Special_Request__c,Commission_Payable__c,Commission_Amount__c,Bank_Name__c,Account_Number__c,Type_of_Order__c,
             IFSC_Code__c,Account_Holder_Name__c,BankAddress__c,PAN_Number__c,PAN_Copy__c,Installation_costs__c,Additional_Warranty__c,Branch__c,Warranty_Cost__c,AMC_offered_to_the_customer__c,AMC_Cost__c,PBG__c,Value_of_PBG__c,Period_of_PBG__c,Cost_of_PBG__c,Summary__c,Cost_Of_IQ_OQ__c,
             Overall_Expenses__c,Region__c,Order_To__c,Ship_to_GST__c,Bill_to_GST__c,Copy_of_the_PAN_Attached__c,Sales_Customer_Service_Personnel_Incharg__c,Is_IQ_OQ_in_our_scope__c,SWIFT_CODE__c,Quote.Total_GST__c,Quote.Grand_Total__c,Branch_Name__c,Quote.Contact.Name,Quote.Contact.FirstName,Quote.Contact.LastName,
             Quote.Contact.Department,Quote.Contact.Email,Quote.Contact.MobilePhone,Delivery_Scheduled__c,Quote.QuoteNumber,Quote.Quote_Number__c,CreatedBy.Name,CreatedBy.Id,CreatedDate,CurrencyIsoCode,Account_Number_PO__c,Bank_Address_PO__c,Bank_Name_PO__c,
             Banker_EmailID_PO__c,Branch_Name_PO__c,IFSC_Code_PO__c,Swift_Code_PO__c,Other_Payment_Terms__c,Expected_Delivery_Date__c,Quote.Quotation_Type__c,Quote.IQ_OQ__c,Additional_Warranty_Duration__c,AMC_Duration__c,CADTerms__c,FreeOfCostSupplyIncluded__c, Order_currency__c
             FROM Order WHERE Id=:recordId];
            if(!listOfOrder.isEmpty()){
                Order ord = listOfOrder[0];
                if (ord.Quote != null && ord.Quote.Contact != null) {
                    String firstName = ord.Quote.Contact.FirstName;
                    String lastName = ord.Quote.Contact.LastName;
                    String fullName = ((String.isNotBlank(firstName) ? firstName + ' ' : '') + (String.isNotBlank(lastName) ? lastName : '')).trim();
                    if (String.isNotBlank(fullName)) {
                        if (String.isBlank(ord.End_User_Name__c) || ord.End_User_Name__c.trim() == (lastName != null ? lastName.trim() : '')) {
                            ord.End_User_Name__c = fullName;
                        }
                        if (String.isBlank(ord.Contact_person_Name__c) || ord.Contact_person_Name__c.trim() == (lastName != null ? lastName.trim() : '')) {
                            ord.Contact_person_Name__c = fullName;
                        }
                    }
                    listOfOrder[0] = ord;
                }
                responseWrapper.orderRecord=listOfOrder;
                response.body='success';
                List<fieldSetFields> listOfFieldsFromFields = new List<fieldSetFields>();
                listOfFieldsFromFields = getFieldsFromFieldSet(boqSectionTableFieldSetApiName,orderProductObjectApiName,listOfOrder[0].CurrencyIsoCode);
                if(!(listOfFieldsFromFields.isEmpty())){
                    Map<String,String> mapOfFieldApiToType=new Map<String,String>();
                    for(fieldSetFields everyField:listOfFieldsFromFields){
                        if(String.isNotEmpty(everyField.fieldName) && String.isNotEmpty(everyField.type)){
                            mapOfFieldApiToType.put(everyField.fieldName, everyField.type);
                        }
                    }
                    responseWrapper.listOfBoqSectionFields = listOfFieldsFromFields;
                    List<String> listOfOrderProductFieldsApiName= new List<String>();
                    for(fieldSetFields everyFieldSetField:listOfFieldsFromFields){
                        listOfOrderProductFieldsApiName.add(everyFieldSetField.fieldName);
                    }
                    if(!(listOfOrderProductFieldsApiName.isEmpty())){
                        String orderProductQueryFields = String.join(listOfOrderProductFieldsApiName, ',');
                        String orderProductDynamicQuery = 'SELECT '+orderProductQueryFields+' FROM '+orderProductObjectApiName+' WHERE OrderId in:listOfOrder';
                        list<SObject> listOfOrderItemRecords = Database.query(orderProductDynamicQuery);
                        if(!listOfOrderItemRecords.isEmpty()){
                            for(SObject everyRecord:listOfOrderItemRecords){
                                for(String everyField:mapOfFieldApiToType.keySet()){
                                    if((String.isNotBlank(String.valueOf(everyRecord.get(everyField))) || String.isNotEmpty(String.valueOf(everyRecord.get(everyField)))) && (mapOfFieldApiToType.get(everyField) == 'percent')){
                                        everyRecord.put(everyField, ((Double.valueOf(String.valueOf(everyRecord.get(everyField))))/100));
                                    }
                                }
                            }
                            responseWrapper.orderProductRecords=listOfOrderItemRecords;
                            response.body='success';
                            //WHERE Sales_Order__c in:listOfOrder
                            List<Free_Of_Cost_Supplies__c> listOfFocRecords= [SELECT Id,Name,Brand__c,Quantity__c,Value__c,Description__c,Vendor_Quote_Attached_Status__c FROM Free_Of_Cost_Supplies__c];
                            if(!(listOfFocRecords.isEmpty())){
                                responseWrapper.focProductRecords = listOfFocRecords;
                                response.body ='success';
                            }else{response.body ='Free Of Cost Supplies records not found.';}
                        }else{response.body='Order Product Records Not Found';}
                    }
                }else{response.isSuccess=false; response.body='Order Product Field Set Fields Not Found.';}
            }else{response.isSuccess=false; response.body='Sales Order Record Not Found';}
        }catch(Exception ex){response.isSuccess=false;response.body=ex.getMessage();}
        responseWrapper.response=response;
        return responseWrapper;
    }
    public static Boolean isCheckEmpty(Object value){
        return value != null || value != '';
    }
    @AuraEnabled
    public static Blob getPDFBlob(String strQuoteId, String quotePDFVFName)
    {
        PageReference pdfPage = new PageReference(quotePDFVFName);
        pdfPage.getParameters().put('recId', strQuoteId);
        Blob pdfContent ;
        if(!test.isrunningtest())
            pdfContent = pdfPage.getContent();
        else
            pdfContent = Blob.valueOf( EncodingUtil.urlEncode('abc', 'UTF-8'));
        return pdfContent;
    }
    public class WrapperClass{
        @AuraEnabled 
        public String message {get;set;}
        @AuraEnabled 
        public String contentDocumentId {get; set;} 
    }
    @AuraEnabled
    public static WrapperClass insertAttachment(String strQuoteId, Blob pdfBody, String pdfName)
    {
        WrapperClass wrap = new WrapperClass();
        String returnMsg = '';
        try {
            List<ContentDocumentLink> lstConDocLink = [Select Id,ContentDocumentId from ContentDocumentLink where LinkedEntityId=:strQuoteId];
            Quote objQuote = [select id,Name,Opportunity.Name from quote where Id =: strQuoteId];
            Integer size = lstConDocLink.size() + 1;
            ContentVersion objContentVersion = new ContentVersion(Title=objQuote.Name+'_'+objQuote.Opportunity.Name+'_v'+size+'.pdf',PathOnClient=objQuote.Opportunity.Name+'_'+lstConDocLink.size()+'.pdf',VersionData=pdfBody);
            insert objContentVersion;
            
            //Get Content Document Id
            Id conDocId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id =:objContentVersion.Id].ContentDocumentId;
            wrap.contentDocumentId = conDocId; 
            //Create ContentDocumentLink 
            ContentDocumentLink cdl = New ContentDocumentLink();
            cdl.LinkedEntityId = strQuoteId;
            cdl.ContentDocumentId = conDocId;
            cdl.shareType = 'V';
            insert cdl;
            returnMsg = objQuote.Name+'_'+objQuote.Opportunity.Name+'_v'+size+'.pdf';
            wrap.message = returnMsg;
            System.debug('wrap:: '+wrap);
        } catch(Exception ex){
            returnMsg = 'Error: '+ex.getMessage();                
        }
        return wrap;
    }
    private static List<fieldSetFields> getFieldsFromFieldSet(String fieldSetName, String objApiName, String orderCurrencyCode){
        List<fieldSetFields> listOfFieldsWrapper = new List<fieldSetFields>();
        try {
            List<Schema.FieldSetMember> listOfFieldFromFieldSet = Schema.getGlobalDescribe().get(objApiName).getDescribe().FieldSets.getMap().get(fieldSetName).getFields();
            if (listOfFieldFromFieldSet != null) {
                for (Schema.FieldSetMember everyFieldSetField : listOfFieldFromFieldSet) {
                    List<String> pickListValues = new List<String>();
                    List<String> pickListLabels = new List<String>();
                    cellAttributes cellAttributesObj = new cellAttributes();
                    cellAttributesObj.alignment = 'left';
                    typeAttributes typeAttributesObj = new typeAttributes();
                    fieldSetFields everyField = new fieldSetFields();
                    everyField.label = everyFieldSetField.getlabel();
                    everyField.fieldName = everyFieldSetField.getFieldPath();
                    everyField.type = (String.valueOf(everyFieldSetField.getType())).toLowerCase();
                    everyField.editable = false;
                    everyField.displayReadOnlyIcon = true;
                    everyField.cellAttributes = cellAttributesObj;
                    if(everyField.type == 'currency'){
                        typeAttributesObj.currencyCode = orderCurrencyCode;
                        typeAttributesObj.step = '0.01';
                    }else if(everyField.type == 'percent'){
                        typeAttributesObj.step = '0.01';
                        typeAttributesObj.minimumIntegerDigits = '1';
                        typeAttributesObj.minimumFractionDigits = '2';
                        typeAttributesObj.maximumFractionDigits = '2';
                    }
                    everyField.typeAttributes = typeAttributesObj;
                    listOfFieldsWrapper.add(everyField);
                }
            }       
        } catch (Exception ex) {
            System.debug('getFieldsFromFieldSet Cause--------->' + ex.getCause());
            System.debug('getFieldsFromFieldSet message--------->' + ex.getMessage());
            System.debug('getFieldsFromFieldSet line number--------->' + ex.getLineNumber());
            return null;
        }
        System.debug('listOfFieldsWrapper-------->'+listOfFieldsWrapper);
        return listOfFieldsWrapper; 
    } 
    @AuraEnabled(cacheable=false)
    public static lightningResponse savedata(String jsonData, String recordId){
        lightningResponse response =new lightningResponse();
        List<ContentDocumentLink> fileRecord = [SELECT ContentDocumentId FROM ContentDocumentLink WHERE LinkedEntityId = :recordId];
        if(fileRecord.size()==0){
            response.isSuccess=false;
            response.body='Please upload file before saving the data.';
        }else{
          Savepoint sp = Database.setSavepoint();
        try{
            response.isSuccess=true; 
            listWrapper objWrap =  (listWrapper) System.JSON.deserialize(jsonData, listWrapper.class);
            if(objWrap != null && (String.isNotEmpty(recordId) || String.isNotBlank(recordId))){
                Order objOrder = new Order();
                objOrder.Id = recordId;
                objOrder.Checklist_Reference__c = objWrap.checkListRefrence;
                objOrder.PoDate = Date.valueOf(objWrap.poDate);
                objOrder.Order_To__c = objWrap.orderTo;
                objOrder.Sales_Customer_Service_Personnel_Incharg__c = objWrap.serviceIncharge;
                objOrder.Branch__c = objWrap.branch;
                objOrder.Region__c = objWrap.region;
                objOrder.PoNumber = objWrap.poRefrence;
                objOrder.Quote_Reference__c = objWrap.quoteRefrence;
                objOrder.Type_of_Order__c = objWrap.typeOfOrder;
                objOrder.EMD_Submitted__c = objWrap.emdSubmitted;
                objOrder.DD_No__c = objWrap.ddNumber;
                objOrder.Port_of_Destination__c = objWrap.portOfDestinationValue;
                objOrder.Insurance__c = objWrap.insuranceTermsValue;
                objOrder.Bill_to_GST__c = objWrap.customerBillGst;
                objOrder.Ship_to_GST__c = objWrap.customerShipGst;
                // Resolve full name from Quote contact if only last name was stored
                String endUserName = objWrap.endUserName;
                List<Order> ordWithContact = [SELECT Quote.Contact.FirstName, Quote.Contact.LastName FROM Order WHERE Id = :recordId LIMIT 1];
                if (!ordWithContact.isEmpty() && ordWithContact[0].Quote?.Contact != null) {
                    String firstName = ordWithContact[0].Quote.Contact.FirstName;
                    String lastName  = ordWithContact[0].Quote.Contact.LastName;
                    String fullName  = ((String.isNotBlank(firstName) ? firstName + ' ' : '') + (String.isNotBlank(lastName) ? lastName : '')).trim();
                    if (String.isNotBlank(fullName) && (String.isBlank(endUserName) || endUserName.trim() == (lastName != null ? lastName.trim() : ''))) {
                        endUserName = fullName;
                    }
                }
                objOrder.End_User_Name__c = endUserName;
                objOrder.Order_currency__c = objWrap.orderCurrency;
                objOrder.Contact_person_Name__c = objWrap.contactPersonName;
                objOrder.End_User_Department__c = objWrap.endUserDepartment;
                objOrder.Contact_person_Department__c = objWrap.contactPersonDepartment;
                objOrder.End_User_Email__c = objWrap.endUserEmail;
                objOrder.Contact_person_Email__c = objWrap.contactPersonEmail;
                objOrder.End_User_Contact_Number__c = objWrap.endUserContact;
                objOrder.Contact_person_Contact__c = objWrap.contactPersonContact;
                objOrder.PO_Terms__c = objWrap.poTermsValue;
                objOrder.Freight_Forwarder_Name__c = objWrap.freightForwarderName;
                objOrder.Freight_Forwarder_Address__c = objWrap.freightForwarderAddress;
                objOrder.Freight_Forwarder_Contact_Name__c = objWrap.freightForwarderContactName;
                objOrder.Freight_Forwarder_Contact_Email_ID__c = objWrap.freightForwarderContactEmail;
                objOrder.Mode_of_Shipment__c = objWrap.modeOfShipment;
                objOrder.Payment_Terms__c = objWrap.paymentTerm;
                objOrder.EPCG_Licence__c = objWrap.epcgLicenseValue;
                objOrder.End_User_Certificate__c = objWrap.eucRequiredValue;
                objOrder.Bank_Name__c = objWrap.bankNameValue;
                objOrder.Branch_Name__c = objWrap.bankBranchNameValue;
                objOrder.IFSC_Code__c = objWrap.bankIfscCodeValue;
                objOrder.SWIFT_CODE__c = objWrap.bankSwiftCodeValue;
                objOrder.Account_Number__c = objWrap.bankAccountNoValue;
                objOrder.BankAddress__c = objWrap.bankAddressValue;
                objOrder.Email_ID__c = objWrap.bankEmailIdValue;
                objOrder.Bank_Name_PO__c = objWrap.bankNameValuePO;
                objOrder.Branch_Name_PO__c = objWrap.bankBranchNameValuePO;
                objOrder.IFSC_Code_PO__c = objWrap.bankIfscCodeValuePO;
                objOrder.Swift_Code_PO__c = objWrap.bankSwiftCodeValuePO;
                objOrder.Bank_Address_PO__c = objWrap.bankAddressValuePO;
                objOrder.Banker_EmailID_PO__c = objWrap.bankEmailIdValuePO;
                objOrder.Account_Holder_Name__c = objWrap.bankAccountHolderNameValue;
                objOrder.PAN_Number__c = objWrap.bankPanNoValue;
                objOrder.Copy_of_the_PAN_Attached__c = objWrap.bankCopyOfPanValue;
                objOrder.Is_IQ_OQ_in_our_scope__c = objWrap.isIqOqInOurScopeValue;
                objOrder.Commission_Payable__c = objWrap.commissionPayableValue;
                objOrder.Additional_Warranty__c = objWrap.additionalWarrantyValue;
                objOrder.AMC_offered_to_the_customer__c = objWrap.amcOfferedValue;
                objOrder.PBG__c = objWrap.pbgAsPerPoValue;
                objOrder.Value_of_PBG__c = objWrap.pbgValue;
                objOrder.List_of_Shipping_Documents__c = objWrap.shippingDocuments;
                objOrder.Special_Request__c = objWrap.specialRequest;
                objOrder.Other_Payment_Terms__c = objWrap.otherPaymentTermsValue;
                objOrder.BG_submitted__c = objWrap.bgSubmitted;
                objOrder.CADTerms__c = objWrap.cadTerm;
                objOrder.FreeOfCostSupplyIncluded__c = objWrap.FreeofCostSupplyIncluded;
                if(String.isNotBlank(objWrap.bankAccountNoValuePO)){
                    objOrder.Account_Number_PO__c = Decimal.valueof(objWrap.bankAccountNoValuePO);
                }
                if(String.isNotBlank(objWrap.expectedDeliveryDateValue)){
                    objOrder.Expected_Delivery_Date__c = Date.valueOf(objWrap.expectedDeliveryDateValue);
                }
                if(String.isNotBlank(objWrap.poDate)){
                    objOrder.PO_Date__c = Date.valueOf(objWrap.poDate);
                }
                if(String.isNotBlank(objWrap.dateOfDD)){
                    objOrder.Date_of_DD__c = Date.valueOf(objWrap.dateOfDD);
                }
                if(String.isNotBlank(objWrap.emdCollectiondate)){
                    objOrder.EMD_Collection_target_date__c = Date.valueOf(objWrap.emdCollectiondate);
                }
                if(String.isNotBlank(objWrap.bgcollectiontarget)){
                    objOrder.BG_Collection_target_date__c = Date.valueOf(objWrap.bgcollectiontarget);
                }
                if(String.isNotBlank(objWrap.valueOfEmd)){
                    objOrder.Value_of_EMD__c = Decimal.valueOf(objWrap.valueOfEmd);
                }
                if(String.isNotBlank(objWrap.valueOfBg)){
                    objOrder.BG_Value__c = Decimal.valueOf(objWrap.valueOfBg);
                }
                if(String.isNotBlank(objWrap.freightForwarderContactNumber)){
                    objOrder.Freight_Forwarder_Contact_Number__c = Decimal.valueof(objWrap.freightForwarderContactNumber);
                }
                if(String.isNotBlank(objWrap.costOfIqAndOQValue)){
                    objOrder.Cost_Of_IQ_OQ__c = Decimal.valueOf(objWrap.costOfIqAndOQValue);
                }
                if(String.isNotBlank(objWrap.commissionAmountValue)){
                    objOrder.Commission_Amount__c = Decimal.valueOf(objWrap.commissionAmountValue);
                }
                if(String.isNotBlank(objWrap.installationCostValue)){
                    objOrder.Installation_costs__c = Decimal.valueOf(objWrap.installationCostValue);
                }
                if(String.isNotBlank(objWrap.warrantyCostValue)){
                    objOrder.Warranty_Cost__c = Decimal.valueOf(objWrap.warrantyCostValue);
                }
                if(String.isNotBlank(objWrap.amcCostValue)){
                    objOrder.AMC_Cost__c = Decimal.valueOf(objWrap.amcCostValue);
                }
                if(String.isNotBlank(objWrap.pbgPeriodValue)){
                    objOrder.Period_of_PBG__c = Decimal.valueOf(objWrap.pbgPeriodValue);
                }
                if(String.isNotBlank(objWrap.pbgPeriodCostValue)){
                    objOrder.Cost_of_PBG__c = Decimal.valueOf(objWrap.pbgPeriodCostValue);
                }
                if(String.isNotBlank(objWrap.overAllExpenseAgainstOrderValue)){
                    objOrder.Overall_Expenses__c = Decimal.valueOf(objWrap.overAllExpenseAgainstOrderValue);
                }
                if(String.isNotBlank(objWrap.fobChargesValue)){
                    objOrder.FOB_Charges__c = Decimal.valueOf(objWrap.fobChargesValue);
                }
                if(String.isNotBlank(objWrap.cifChargesValue)){
                    objOrder.CIF_Charges__c = Decimal.valueOf(objWrap.cifChargesValue);
                }
                if(String.isNotBlank(objWrap.customDutyValue)){
                    objOrder.Customs_Duty_Charges__c = Decimal.valueOf(objWrap.customDutyValue);
                }
                if(String.isNotBlank(objWrap.clearanceChargesValue)){
                    objOrder.Clearance_Charges__c = Decimal.valueOf(objWrap.clearanceChargesValue);
                }      
                if(String.isNotBlank(objWrap.transportChargesValue)){
                    objOrder.Transporation_Charges__c = Decimal.valueOf(objWrap.transportChargesValue);
                }
                if(String.isNotBlank(objWrap.gstInrDutyValue)){
                    objOrder.GST__c = Decimal.valueOf(objWrap.gstInrDutyValue);
                }
                if(String.isNotBlank(objWrap.grandTotalValue)){
                    objOrder.Grand_Total__c = Decimal.valueOf(objWrap.grandTotalValue);
                }
                if(String.isNotBlank(objWrap.amcDurationValue)){
                    objOrder.AMC_Duration__c = Integer.valueOf(objWrap.amcDurationValue);
                }
                if(String.isNotBlank(objWrap.warrantyDurationValue)){
                    objOrder.Additional_Warranty_Duration__c = Integer.valueOf(objWrap.warrantyDurationValue);
                }
                update objOrder;
                // if(String.isNotBlank(objWrap.quoteId)){
                //     Quote quoteObj=new Quote();
                //     quoteObj.Id= objWrap.quoteId;
                //     quoteObj.IQ_OQ__c= objWrap.isIqOqInOurScopeValue;
                //     update quoteObj;
                // }
                response.body='success';
                if(!(objWrap.focSuppliesRecords.isEmpty()) && objWrap.FreeofCostSupplyIncluded == 'Yes'){
                    List<Free_Of_Cost_Supplies__c> listOfFocSuppliesRecords=new List<Free_Of_Cost_Supplies__c>();
                    for(FocSuppliesRecords everyFocRecord:objWrap.focSuppliesRecords){
                        Free_Of_Cost_Supplies__c focRecord =new Free_Of_Cost_Supplies__c();
                        if(!(String.isEmpty(everyFocRecord.recordId))){
                            System.debug(everyFocRecord.recordId);                            
                            focRecord.Id= everyFocRecord.recordId;
                        }/*else{
                            focRecord.Sales_Order__c = recordId;
                        }*/
                        focRecord.Brand__c =everyFocRecord.productBrand;
                        focRecord.Description__c =everyFocRecord.productDescription;
                        if(!(String.isEmpty(everyFocRecord.quantity))){
                            focRecord.Quantity__c =Integer.valueOf(everyFocRecord.quantity);
                        }else{
                            focRecord.Quantity__c = 0;
                        }
                        if(!(String.isEmpty(everyFocRecord.value))){
                            focRecord.Value__c =Integer.valueOf(everyFocRecord.value);
                        }else{
                            focRecord.Value__c = 0;
                        }
                        focRecord.Vendor_Quote_Attached_Status__c =everyFocRecord.vendorQuoteAttached;
                        listOfFocSuppliesRecords.add(focRecord);
                    }
                    if(!(listOfFocSuppliesRecords.isEmpty())){
                        upsert listOfFocSuppliesRecords;
                        response.body='success';
                    }
                }
            }else{
                response.isSuccess=false;
                response.body='Data not found to update the record.';
            }
        }catch(Exception ex){
            Database.rollback(sp);
            System.debug('savedata----------->'+ ex.getStackTraceString());
            System.debug('savedata----------->'+ ex.getTypeName());
            System.debug('savedata----------->'+ ex.getCause());
            System.debug('savedata----------->'+ ex.getMessage());
            System.debug('savedata----------->'+ ex.getLineNumber());
            response.isSuccess=false;
            response.body=ex.getMessage();
        }  
        }
        
        return response;
    }
    @AuraEnabled
    public static LightningResponse deleteRecord(String recordId){
        LightningResponse response =new LightningResponse();
        Savepoint sp = Database.setSavepoint();
        try{
            response.isSuccess=true;
            if(String.isNotBlank(recordId)){
                Free_Of_Cost_Supplies__c focRecord = new Free_Of_Cost_Supplies__c();
                focRecord.Id=recordId;
                delete focRecord;
                response.body = 'Record Deleted Successfully';
            }
        }catch(Exception ex){
            System.debug('savedata----------->'+ ex.getMessage());
            System.debug('savedata----------->'+ ex.getLineNumber());
            response.isSuccess=false;
            response.body=ex.getMessage();
            Database.rollback(sp);
        }
        return response;
    } 
    public class getDataWrapper{
        @AuraEnabled
        public List<Order> orderRecord;
        @AuraEnabled
        public List<fieldSetFields> listOfBoqSectionFields;
        @AuraEnabled
        public List<SObject> orderProductRecords;
        @AuraEnabled
        public List<Free_Of_Cost_Supplies__c> focProductRecords;
        @AuraEnabled
        public lightningResponse response;
    }
    public class fieldSetFields{
        @AuraEnabled
        public String label;
        @AuraEnabled
        public String fieldName;
        @AuraEnabled
        public String type;
        @AuraEnabled
        public Boolean editable;
        @AuraEnabled
        public Boolean displayReadOnlyIcon;
        @AuraEnabled
        public typeAttributes typeAttributes;
        @AuraEnabled
        public cellAttributes cellAttributes;
    }
    public class cellAttributes{
        @AuraEnabled
        public String alignment;       
    }
    public class typeAttributes{
        @AuraEnabled
        public String currencyCode;
        @AuraEnabled
        public String step; 
        @AuraEnabled
        public String minimumIntegerDigits;
        @AuraEnabled
        public String minimumFractionDigits;
        @AuraEnabled
        public String maximumFractionDigits;  
        @AuraEnabled
        public String minimumSignificantDigits;
        @AuraEnabled
        public String maximumSignificantDigits;      
    }
    public class lightningResponse{
        @AuraEnabled
        public Boolean isSuccess;
        @AuraEnabled
        public String body;
    }
    public class listWrapper {
        public String quoteId;
        public String shippingDocuments;
        public String specialRequest;
        public String poDate;
        public String checkListRefrence;
        public String orderTo;
        public String serviceIncharge;
        public String branch;
        public String region;
        public String customerCompany;
        public String poRefrence;
        public String quoteRefrence;
        public String typeOfOrder;
        public String customerType;
        public String emdSubmitted;
        public String valueOfEmd;
        public String ddNumber;
        public String dateOfDD;
        public String emdCollectiondate;
        public String bgSubmitted;
        public String valueOfBg;
        public String bgcollectiontarget;
        // public String customerBillAdd;
        // public String customerShipAdd;
        public String customerBillGst;
        public String customerShipGst;
        public String endUserName;
        public String orderCurrency;
        public String endUserDepartment;
        public String endUserEmail;
        public String endUserContact;
        public String contactPersonName;
        public String contactPersonDepartment;
        public String contactPersonEmail;
        public String contactPersonContact;
        public String poTermsValue;
        public String freightForwarderName;
        public String freightForwarderAddress;
        public String freightForwarderContactName;
        public String freightForwarderContactEmail;
        public String freightForwarderContactNumber;
        public String portOfDestinationValue;
        public String insuranceTermsValue;
        public String modeOfShipment;
        public String paymentTerm;
        public String cadTerm;
        public String FreeofCostSupplyIncluded;
        public String epcgLicenseValue;
        public String eucRequiredValue;
        public String bankNameValue;
        public String bankIfscCodeValue;
        public String bankBranchNameValue;
        public String bankSwiftCodeValue;
        public String bankAccountNoValue;
        public String bankAddressValue;
        public String bankEmailIdValue;
        public String bankNameValuePO;
        public String bankIfscCodeValuePO;
        public String bankBranchNameValuePO;
        public String bankSwiftCodeValuePO;
        public String bankAccountNoValuePO;
        public String bankAddressValuePO;
        public String bankEmailIdValuePO;
        public String bankAccountHolderNameValue;
        public String bankPanNoValue;
        public String bankCopyOfPanValue;
        public String isIqOqInOurScopeValue;
        public String costOfIqAndOQValue;
        public String subTotal1Value;
        public String commissionPayableValue;
        public String commissionAmountValue;
        public String installationCostValue;
        public String additionalWarrantyValue;
        public String warrantyCostValue;
        public String amcOfferedValue;
        public String amcCostValue;
        public String pbgAsPerPoValue;
        public String pbgValue;
        public String pbgPeriodValue;
        public String pbgPeriodCostValue;
        public String overAllExpenseAgainstOrderValue;
        public String subTotalValue;
        public String fobChargesValue;
        public String cifChargesValue;
        public String customDutyValue;
        public String clearanceChargesValue;
        public String transportChargesValue;
        public String gstInrDutyValue;
        public String grandTotalValue;
        public String expectedDeliveryDateValue;
        public String otherPaymentTermsValue;
        public String amcDurationValue;
        public String warrantyDurationValue;
        public List<FocSuppliesRecords> focSuppliesRecords;
    }
    public class FocSuppliesRecords {
        public String recordId;
        public String productBrand;
        public String productDescription;
        public String quantity;
        public String value;
        public String vendorQuoteAttached;
    }
}