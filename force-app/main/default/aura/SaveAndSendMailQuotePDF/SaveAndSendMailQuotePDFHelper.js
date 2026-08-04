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
    
    validateEmail : function(emailAddress) {        
        const re = /^(([^<>()[\]\\.,;:\s@"]+(\.[^<>()[\]\\.,;:\s@"]+)*)|(".+"))@((\[[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\])|(([a-zA-Z\-0-9]+\.)+[a-zA-Z]{2,}))$/;
    	return re.test(String(emailAddress).toLowerCase());
    },
    
    fetchTemplates : function(component, event, helper) { 
    	let action = component.get("c.getTemplates");
        action.setCallback(this, function(response) {
            console.log('response----Helper-->'+response.getReturnValue());
            component.set("v.templates",response.getReturnValue());
                 });
        $A.enqueueAction(action); 
    },
    SendBody: function(component, event, helper) {
        debugger;
   let recIds= component.get("v.recordId");
    var action = component.get("c.getEmailTemplateBody");
    action.setParams({ recordId: recIds });

    action.setCallback(this, function(response) {
        var state = response.getState();
        if (state === "SUCCESS") {
            var emailTemplateBody = response.getReturnValue();

           
            component.set("v.emailbody", emailTemplateBody);

        } else {
            console.error('Failed to get email template body. State: ' + state);
        }
    });

    $A.enqueueAction(action);
}

    
})