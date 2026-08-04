({
    doInit: function(component, event, helper) {
        let recId = component.get("v.recordId");
        var action = component.get("c.getQuoteStatus");
        action.setParams({"quoteId": recId});
        action.setCallback(this, function(response) {
            var state = response.getState();
            if (state === "SUCCESS") {
                helper.saveAndLoadPdf(component, event, helper);
            } else {
                component.set("v.showErrorIfNotApproved", true);
            }
        });
        $A.enqueueAction(action);
    },

    closeModal : function(component, event, helper) {
        $A.get('e.force:refreshView').fire();
        helper.helperCloseModal(component, event, helper);
    },

    saveQuote : function(component, event, helper) {
        helper.saveAndLoadPdf(component, event, helper);
    },

    sendEmail : function(component, event, helper) {
        let recId = component.get("v.recordId");
        let action = component.get("c.sendQuotePDF");
        action.setParams({ strQuoteId : recId });

        action.setCallback(this, function(response) {
            var state = response.getState();
            if (state === "SUCCESS") {
                helper.helperShowToast('success', response.getReturnValue(), 'success');
            } else {
                helper.helperShowToast('error', response.getReturnValue(), 'error');
            }
            helper.helperCloseModal(component, event, helper);
            $A.get('e.force:refreshView').fire();
        });
        $A.enqueueAction(action);
    },

    renderSendEmailCmp : function(component, event, helper) {
        if (component.get("v.isapprove") == false && component.get("v.customCount") > 0) {
            helper.helperShowToast('error', 'Quote is not approved.', 'error');
        } else {
            component.set("v.renderEmailCmp", true);
        }
    }
})