({
    helperCloseModal : function(component, event, helper) {
        $A.get("e.force:closeQuickAction").fire();
    },

    helperShowToast : function(toastTitle, toastMsg, toastType){
        var toastEvent = $A.get("e.force:showToast");
        toastEvent.setParams({
            "title": toastTitle,
            "message": toastMsg,
            "type": toastType
        });
        toastEvent.fire();
    },

    saveAndLoadPdf : function(component, event, helper) {
        let recId = component.get("v.recordId");
        let action = component.get("c.saveQuotePDF");
        action.setParams({ strQuoteId : recId });

        action.setCallback(this, function(response) {
            var state = response.getState();
            if (state === "SUCCESS") {
                var result = response.getReturnValue();
                helper.helperShowToast('success', result.message, 'success');

                if (result.contentDocumentId) {
                    let urlAction = component.get("c.getFileDownloadUrl");
                    urlAction.setParams({ contentDocumentId: result.contentDocumentId });
                    urlAction.setCallback(this, function(urlResponse) {
                        var urlState = urlResponse.getState();
                        if (urlState === "SUCCESS") {
                            component.set("v.quotePDF_URL", urlResponse.getReturnValue() + '#view=FitH');
                        } else {
                            var errors = urlResponse.getError();
                            var errMsg = (errors && errors[0] && errors[0].message) ? errors[0].message : 'Unable to load PDF preview';
                            helper.helperShowToast('error', errMsg, 'error');
                        }
                    });
                    $A.enqueueAction(urlAction);
                }
            } else {
                helper.helperShowToast('error', 'Failed to save PDF', 'error');
            }
        });
        $A.enqueueAction(action);
    }
})