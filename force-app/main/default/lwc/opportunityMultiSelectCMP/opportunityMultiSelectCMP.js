import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import saveSelections from '@salesforce/apex/LeadVendorLookupController.saveSelections';

export default class OpportunityMultiSelectCMP extends LightningElement {
    @api recordId;
    @track isSaving = false;
    @track isEditMode = false;

    handleEdit() {
        this.isEditMode = true;
    }

    handleCancel() {
        this.isEditMode = false;
    }

    async handleSave() {
        this.isSaving = true;
        try {
            // Use querySelector to get the child component
            const lookupCmp = this.template.querySelector('c-dependent-multi-select-lookup');
            if (!lookupCmp) {
                throw new Error('Lookup component not found');
            }

            // Call the public getSelections() method
            const selections = lookupCmp.getSelections();
            
            // Convert to JSON string for Apex
            const selectionsJson = JSON.stringify(selections);

            // Save using the controller
            await saveSelections({ 
                leadId: this.recordId, 
                selectionsJson: selectionsJson 
            });

            this.showToast('Success', 'Vendor and product selections saved successfully', 'success');
            
            // Return to view mode
            this.isEditMode = false;
            
            // Wait for the next render cycle before querying the chips component
            setTimeout(async () => {
                const chipsComponent = this.template.querySelector('c-lead-vendor-chips');
                if (chipsComponent) {
                    await chipsComponent.refresh();
                }
            }, 0);
        } catch (error) {
            this.showToast('Error', this.normalizeError(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    normalizeError(e) {
        if (!e) return 'Unknown error';
        if (Array.isArray(e.body)) return e.body.map(x => x.message).join('; ');
        if (e.body && typeof e.body.message === 'string') return e.body.message;
        if (typeof e.message === 'string') return e.message;
        return JSON.stringify(e);
    }
}