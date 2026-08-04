({
    closeModal : function(component, event, helper) {
        // Standard Aura event to close the quick action panel
        $A.get("e.force:closeQuickAction").fire();
    }
})