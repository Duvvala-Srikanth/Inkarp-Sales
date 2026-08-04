({
    doInit: function(component, event, helper) {
        let recId = component.get("v.recordId");

        let action = component.get("c.insertAttachment");
        action.setParams({ SalesorderId: recId });
        action.setCallback(this, function(response) {
            var state = response.getState();
            if (state === "SUCCESS") {
                var retVal = response.getReturnValue();
                var msg = (retVal && retVal.message) ? retVal.message : 'Done';
                helper.helperShowToast('Order Checklist PDF', msg, 'success');

                if (retVal && retVal.contentDocumentId) {
                    let urlAction = component.get("c.getFileDownloadUrl");
                    urlAction.setParams({ contentDocumentId: retVal.contentDocumentId });
                    urlAction.setCallback(this, function(urlResponse) {
                        var urlState = urlResponse.getState();
                        if (urlState === "SUCCESS") {
                            var pdfUrl = urlResponse.getReturnValue();
                            //helper.helperShowToast('DEBUG URL', pdfUrl, 'info');
                            component.set("v.salesOrderPDF_URL", pdfUrl);
                        } else {
                            var errors = urlResponse.getError();
                            var errMsg = (errors && errors[0] && errors[0].message) ? errors[0].message : 'Unable to load PDF preview';
                            helper.helperShowToast('Error', errMsg, 'error');
                        }
                    });
                    $A.enqueueAction(urlAction);
                }
            } else {
                var errors = response.getError();
                var errMsg = (errors && errors[0] && errors[0].message) ? errors[0].message : 'Unknown error';
                helper.helperShowToast('Error', errMsg, 'error');
            }
        });
        $A.enqueueAction(action);
    },


    closeModal : function(component, event, helper) {        
        $A.get('e.force:refreshView').fire();
        helper.helperCloseModal(component, event, helper);
    },
    

    
})