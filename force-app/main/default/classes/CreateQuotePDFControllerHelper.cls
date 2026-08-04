public class CreateQuotePDFControllerHelper {
    
    @AuraEnabled
    public static List<EmailTemplate> getTemplates() {
        return [SELECT Id, Body,subject, DeveloperName, HtmlValue, Name, Markup from EmailTemplate where name = 'Quote Template'];
    }
    @AuraEnabled
     public static String getEmailTemplateBody(String recordId) {
    Quote quote = [SELECT Id, Contact.Name, Name FROM Quote WHERE Id = :recordId LIMIT 1];

    EmailTemplate template = [SELECT Id, Body, DeveloperName, HtmlValue, Name, Markup FROM EmailTemplate WHERE Name = 'Quote Template' LIMIT 1];

    String body = template.HtmlValue;
    
    return body;
}

    @AuraEnabled
    public static String sendMailAlongAttachment(String strQuoteId, String toaddress, String ccaddress, String body, String templateId, String subject,List<String> attachment) {
        System.debug('Record Id------>'+strQuoteId);
       // Blob myBlob = Blob.valueOf(attachment);
         Quote quote = [SELECT Id, Contact.Name, Name FROM Quote WHERE Id = :strQuoteId LIMIT 1];

    EmailTemplate template = [SELECT Id, Body, DeveloperName, HtmlValue, Name, Markup FROM EmailTemplate WHERE Name = 'Quote Template' LIMIT 1];

    String emailBody = template.HtmlValue;
    
   



        System.debug('Record Id------>'+strQuoteId+attachment);
        Set<String> setOfAtchmntIds = new Set<String>();
        for(String id : attachment){
             setOfAtchmntIds.add(id.replaceAll('"', ''));
        }
        system.debug('setOfAtchmntIds'+setOfAtchmntIds);
        
        System.debug(templateId);
        String htmlBody;
        if(templateId != null && templateId != ''){
            EmailTemplate lstTemp =[Select Id,Name,Body,HtmlValue,Subject  from EmailTemplate where Id=:templateId ];
            
            
            if(lstTemp.HtmlValue!= null){
                htmlBody = lstTemp.HtmlValue;
                htmlBody = htmlBody.replace('{!recordId}',strQuoteId );
            }
        }
       
      
        
        String returnMsg = '';          
        
        if(String.isNotBlank(strQuoteId)){ 
            
            try{
                List<Quote> lstQuote = [SELECT Id, Name, Contact.Email, Contact.Name FROM Quote WHERE Id =: strQuoteId]; 
                
                String quotePDFVFName = Label.Quote_PDF_VF_Name;
                Blob pdfContent = QuotePDFController.getPDFBlob(strQuoteId, quotePDFVFName);
                
               // QuotePDFController.WrapperClass wrap = new QuotePDFController.WrapperClass();
               // wrap = QuotePDFController.insertAttachment(strQuoteId, pdfContent, 'Quote PDFs');
               // returnMsg = wrap.message;
                
                 List<ContentDocumentLink> lstConDocLink = [Select Id,ContentDocumentId from ContentDocumentLink where LinkedEntityId=:strQuoteId];
            Quote objQuote = [select id,Name,Opportunity.Name from quote where Id =: strQuoteId];
            Integer size = lstConDocLink.size();
            returnMsg = objQuote.Name+'_'+objQuote.Opportunity.Name+'_v'+size+'.pdf';
                // returnMsg = CreateQuotePDFController.insertAttachment(strQuoteId, pdfContent, 'Quote PDFs');
                
                List<Messaging.Emailfileattachment> fileAttachments = new List<Messaging.Emailfileattachment>();
                Messaging.EmailFileAttachment ObjEmailFile = new Messaging.EmailFileAttachment();
                ObjEmailFile.setFileName(returnMsg);
                ObjEmailFile.setBody(pdfContent);
                 fileAttachments.add(ObjEmailFile); 
                if(setOfAtchmntIds.size()>0){
                    for (ContentDocumentLink a : [SELECT id,ContentDocument.Title,ContentDocument.FileType,ContentDocument.FileExtension,
                                                  ContentDocument.LatestPublishedVersionId,ContentDocument.LatestPublishedVersion.VersionData  
                                                  FROM ContentDocumentLink WHERE ContentDocumentId IN : setOfAtchmntIds Limit 1])
                    {
                        Messaging.Emailfileattachment efa = new Messaging.Emailfileattachment();
                        efa.setFileName(a.ContentDocument.Title+'.'+a.ContentDocument.FileExtension);
                        efa.setBody(a.ContentDocument.LatestPublishedVersion.VersionData);
                        
                        fileAttachments.add(efa);
                    }
                }
                
                

               
                
                Messaging.SingleEmailMessage Objemail = new Messaging.SingleEmailMessage();
                
                Objemail.setToAddresses(toaddress.split(','));
                
                if(String.isNotBlank(ccaddress)) {
                    Objemail.setCcAddresses(ccaddress.split(','));
                }
                String bodyvalue;
                Objemail.setFileAttachments(fileAttachments);
                if(templateId!=null && templateId!='') {
                    Objemail.setTemplateId(templateId);
                    Objemail.setTargetObjectId(lstQuote[0].ContactId);
                    Objemail.setWhatId(lstQuote[0].Id);
                    Objemail.setHtmlBody(emailBody);
                } else{
                    system.debug('body'+body);
                    //bodyvalue = body.replaceAll('<p><br></p>', '');
                    //bodyvalue = bodyvalue.replaceAll('<br>', '');
                    //bodyvalue = bodyvalue.replaceAll('\\s+', ' '); 
                    //Objemail.setPlainTextBody(bodyvalue); 
                    bodyvalue = body.replaceAll('<p>', '');
                    bodyvalue = bodyvalue.replaceAll('</p>', '');
                    Objemail.setHtmlBody(emailBody);
                    Objemail.setSubject(subject);
                }
                Messaging.SendEmailResult [] rsendmailResult = Messaging.sendEmail(new Messaging.SingleEmailMessage[] {Objemail});
             
                EmailMessage mess = new EmailMessage();
                mess.RelatedToId = lstQuote[0].id;
                mess.HtmlBody = emailBody;
                mess.Subject = subject;
                mess.ToAddress = toaddress;
                mess.FromAddress = UserInfo.getUserEmail(); 
                mess.FromName = UserInfo.getFirstName()+' '+UserInfo.getLastName();
                mess.Status = '3';
                mess.MessageDate = system.today();
                insert mess;

                
              /*  ContentDocumentLink contentDocuLink = new ContentDocumentLink();
                contentDocuLink.contentDocumentId = wrap.contentDocumentId;
                contentDocuLink.LinkedEntityId = mess.Id;
                contentDocuLink.ShareType = 'V';
              //  contentDocuLink.Visibility = 'InternalUsers';
                insert contentDocuLink; 

                System.debug('contentDocuLink:: '+contentDocuLink);
               System.debug('mess:: '+mess);*/
                
                returnMsg = 'Quote PDF saved and sent successfully. ';
            } catch(exception ex) {
                returnMsg = 'Error: '+ex.getMessage();                
            }
            
        }
        
        return returnMsg;
    }
   
    
    @AuraEnabled
    public static String uploadFile(String fileName, Blob fileBody, String parentId) {
        // Create a ContentVersion
        ContentVersion cv = new ContentVersion();
        cv.Title = fileName;
        cv.VersionData = fileBody;
        cv.PathOnClient = '/' + fileName;
        insert cv;

        // Create a ContentDocumentLink to attach the ContentVersion to a record (e.g., an Account)
        ContentDocumentLink cdl = new ContentDocumentLink();
        cdl.ContentDocumentId = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
        cdl.LinkedEntityId = parentId; // Set this to the record's ID where you want to link the document
        cdl.ShareType = 'V'; // 'V' for sharing with all users who have access to the record
        cdl.Visibility = 'AllUsers'; // Can be 'AllUsers' or 'InternalUsers'
        insert cdl;

        // Return the ContentDocument ID
        return cdl.ContentDocumentId;
    }
}