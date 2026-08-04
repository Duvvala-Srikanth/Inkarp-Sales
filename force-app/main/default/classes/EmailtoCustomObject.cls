public with sharing class EmailtoCustomObject implements Messaging.InboundEmailHandler {
    public Messaging.InboundEmailResult handleInboundEmail(Messaging.InboundEmail email, Messaging.InboundEnvelope envelope) {
        Messaging.InboundEmailResult result = new Messaging.InboundEmailResult();
        try {
            // Basic email fields
            String strBody = email.plainTextBody != null ? email.plainTextBody : email.htmlBody;
            String strFrom = email.fromAddress;
			String strFromName = email.fromName;
            String strSubject = email.subject;
            System.debug('strSubject: '+strSubject);
            System.debug('body: '+strBody);

            Lead leadToInsert = new Lead();
            Id existingLeadId = isLeadAlreadyExists(strFrom, strSubject);
            String extractedEmail = null;
            String extractedName = null;

            // Extract from forwarded email body
            if(strBody != null){
                Pattern p = Pattern.compile('From:\\s*(.*?)\\s*<(.+?)>');
                Matcher m = p.matcher(strBody);

                if(m.find()){
                    extractedName = m.group(1);
                    extractedEmail = m.group(2);
                }
            }
            if(existingLeadId != null){
                leadToInsert.Id = existingLeadId;
            }else{

                // Set Name
                if(extractedName != null){
                    List<String> nameParts = extractedName.split(' ');
                    leadToInsert.FirstName = nameParts.size() > 1 ? nameParts[0] : '';
                    leadToInsert.LastName = nameParts.size() > 1 ? nameParts[1] : extractedName;
                } else {
                    leadToInsert.LastName = strFromName;
                }

                // Set Email
                leadToInsert.Email = extractedEmail != null ? extractedEmail : strFrom;

                leadToInsert.Company = 'Individual';
                leadToInsert.LeadSource = 'Email';
                leadToInsert.UnRegistered_Business__c = true;
            }
            // if(existingLeadId != null){
            //     leadToInsert.Id = existingLeadId;
            // }else{
            //     leadToInsert.LastName = strFromName;
            //     leadToInsert.Company = 'Individual';
            //     leadToInsert.LeadSource = 'Email';
            //     leadToInsert.Email = strFrom;
            //     leadToInsert.UnRegistered_Business__c = true;
            // }
            
			leadToInsert.Description = 'Subject: '+strSubject + '\nBody: ' +strBody;
 
            Database.UpsertResult[] upsertResult = Database.upsert(new List<Lead>{leadToInsert}, false);
            Id idLead = null;
            if (upsertResult != null && upsertResult.size() > 0 && upsertResult[0].isSuccess()) {
                idLead = upsertResult[0].getId();
            } else {
                if (upsertResult != null && upsertResult.size() > 0) {
                    for (Database.Error err : upsertResult[0].getErrors()) {
                        System.debug(LoggingLevel.WARN, 'Lead insert error: ' + err.getMessage());
                    }
                }
            }
 
            // Handle attachments: convert inbound attachments to ContentVersion linked to Lead (if created)
            if (idLead != null) {
                List<ContentVersion> listContentVersions = new List<ContentVersion>();
 
                // Binary attachments (file attachments)
                if (email.binaryAttachments != null && !email.binaryAttachments.isEmpty()) {
                    for (Messaging.InboundEmail.BinaryAttachment binAtt : email.binaryAttachments) {
                        if (binAtt != null && binAtt.body != null) {
                            ContentVersion cv = new ContentVersion();
                            String strFileName = String.isBlank(binAtt.fileName) ? 'attachment' : binAtt.fileName;
                            cv.Title = getTitleFromFileName(strFileName);
                            cv.PathOnClient = '/' + strFileName;
                            cv.VersionData = binAtt.body;
                            cv.FirstPublishLocationId = idLead;
                            listContentVersions.add(cv);
                        }
                    }
                }
 
                // Text attachments
                if (email.textAttachments != null && !email.textAttachments.isEmpty()) {
                    for (Messaging.InboundEmail.TextAttachment txtAtt : email.textAttachments) {
                        if (txtAtt != null && !String.isBlank(txtAtt.body)) {
                            ContentVersion cv = new ContentVersion();
                            String strFileName = String.isBlank(txtAtt.fileName) ? 'attachment.txt' : txtAtt.fileName;
                            cv.Title = getTitleFromFileName(strFileName);
                            cv.PathOnClient = '/' + strFileName;
                            cv.VersionData = Blob.valueOf(txtAtt.body);
                            cv.FirstPublishLocationId = idLead;
                            listContentVersions.add(cv);
                        }
                    }
                }
 
                if (!listContentVersions.isEmpty()) {
                    try {
                        insert listContentVersions;
                    } catch (Exception e) {
                        System.debug(LoggingLevel.WARN, 'Failed to insert ContentVersions for lead ' + idLead + ' : ' + e.getMessage());
                    }
                }
            } 
            // Note: Approval is removed from this handler, uncomment below line to enable approval process.
            // sendForApporval(leadToInsert);
            result.success = true;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'ResumeEmailHandler error: ' + e.getMessage() + ' stack:' + e.getStackTraceString());
            result.success = false;
        }
        return result;
    }

    /**Description: This method checks existing lead based on user email and subject.
    */
    private static Id isLeadAlreadyExists(String incomingEmail, String incomingReplySubject){
        String subject = ''; 
        if(!incomingReplySubject.contains('Re:')){
            return null;
        }
        subject = incomingReplySubject.split('Re:')[1];
        // check existing lead if it has same user email and subject then use existing lead to update,
        // otherwise create new.
        for (Lead lead : [SELECT Id, Email, Description FROM Lead WHERE Email = :incomingEmail]) {
            if(lead.Description != null && lead.Description.contains(subject)){
                return lead.Id;
            }
        }
        return null;
    }
 
    // Helper: derive title from filename
    private static String getTitleFromFileName(String strFileName) {
        if (String.isBlank(strFileName)) {
            return 'attachment';
        }
        Integer intSlash = strFileName.lastIndexOf('/');
        String strName = intSlash > -1 ? strFileName.substring(intSlash+1) : strFileName;
        Integer intDot = strName.lastIndexOf('.');
        return (intDot > -1) ? strName.substring(0, intDot) : strName;
    }
    public static void sendForApporval(Lead record){
        // Create an approval request for the account
        Approval.ProcessSubmitRequest req1 = new Approval.ProcessSubmitRequest();
        req1.setComments('Submitting request for approval.');
        req1.setObjectId(record.Id);
        
        // Submit the approval request for the account
        Approval.ProcessResult result = Approval.process(req1);
    }
}