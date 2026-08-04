({
	doInit : function(component, event, helper) {        
        component.find("recordLoader").reloadRecord(true,$A.getCallback(function(response) {
            var quote = component.get("v.quoteRecord");
            if(quote){
                if(quote.ContactId) {
                    component.set("v.toaddress",quote.Contact.Email);
                }
            }
           

    var subject = 'Your Quote Pdf';
    component.set("v.subject", subject);
        }));
        helper.fetchTemplates(component, event, helper);
        helper.SendBody(component,event,helper);
	},
    closeModal : function(component, event, helper) {        
		helper.helperCloseModal(component, event, helper);
	},
    
    uploadFile: function(component, event, helper){
        var uploadedFiles = component.get("v.files");
        var singleFile = event.getParam("files");
        //console.log('document Id2-->'+singleFile.get('documentId'));
        for(var i = 0; i < singleFile.length; i++){
            console.log('elements--'+JSON.stringify(singleFile[i].documentId));
            uploadedFiles.push(JSON.stringify(singleFile[i].documentId));
        }
        component.set("v.files", uploadedFiles);
        console.log('hhhh',uploadedFiles)
    },

    sendEmail : function(component, event, helper) { 

		let recId = component.get("v.recordId");
        let toaddress = component.get("v.toaddress");
        if(!toaddress) {
            helper.helperShowToast('error', 'At least one email address should be present in To Address', 'error'); 
            return;
        }
        var toaddresses = toaddress.split(",");
        for (let x of toaddresses) {
            if(!helper.validateEmail(x)) {
                helper.helperShowToast('error', 'Please enter the To Addresses in correct format, multiple addresses should be comma seperated', 'error'); 
                return;
            }
        }
        let ccaddress = component.get("v.ccaddress");
        if(ccaddress) {
            var ccaddresses = ccaddress.split(",");
            for (let x of ccaddresses) {
                if(!helper.validateEmail(x)) {
                    helper.helperShowToast('error', 'Please enter CC Addresses in correct format, multiple addresses should be comma seperated', 'error'); 
                    return;
                }
            }
        }
        
        let body = component.get("v.emailbody");
        let subject = component.get("v.subject");
       
        let templateId = component.get("v.selectedTemplateId");
        if(!templateId) {
            if(!subject) {
                helper.helperShowToast('error', 'Please enter the Subject', 'error'); 
                return;
            }
            if(!body) {
                helper.helperShowToast('error', 'Please enter the Email Content', 'error'); 
                return;
            }
        }
        console.log('fileatt--->'+(component.get('v.files')));
        var action = component.get("c.sendMailAlongAttachment");
        action.setParams({ strQuoteId : recId ,
                          toaddress: toaddress,
                          ccaddress: ccaddress,
                          body: body,
                          templateId: templateId,
                          subject: subject === undefined ? '' :subject,
                          attachment:component.get("v.files")});
        
        action.setCallback(this, function(response) {
            var state = response.getState();
            console.log('state ============ ',state);
            if (state === "SUCCESS") {
                helper.helperShowToast('success', response.getReturnValue(), 'success');
            }else{
                 console.log('state ============ ',response);
                helper.helperShowToast('error', response.getReturnValue(), 'error');                
            }
            helper.helperCloseModal(component, event, helper);
			$A.get('e.force:refreshView').fire();
        });
        $A.enqueueAction(action); 
	},
    
})