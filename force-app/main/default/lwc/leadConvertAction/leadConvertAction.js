import { LightningElement, api, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getLeadState from '@salesforce/apex/LeadConvertController.getLeadState';
import convertLead from '@salesforce/apex/LeadConvertController.convertLead';
import submitForApproval from '@salesforce/apex/LeadConvertController.submitForApproval';
import resetApprovalStatus from '@salesforce/apex/LeadConvertController.resetApprovalStatus';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class LeadConvertAction extends NavigationMixin(LightningElement) {
    @api recordId;
    @track state;
    isLoading = true;
    errorMessage;

    // prevent multiple auto actions
    didAutoConvert = false;
    didAutoSubmit = false;

    connectedCallback() {
        this.loadState();
    }

    async loadState() {
        this.isLoading = true;
        try {
            const data = await getLeadState({ leadId: this.recordId });
            this.state = data;
            this.errorMessage = undefined;
            this.isLoading = false;
            this.runAutoLogic();
        } catch (error) {
            // eslint-disable-next-line no-console
            console.error(error);
            this.errorMessage = 'Unable to load lead state';
            this.isLoading = false;
        }
    }

    async refreshState() {
        await this.loadState();
    }

    runAutoLogic() {
        if (!this.isConverted) {
            // Check isApproved FIRST before any other branch
            if (this.isApproved && !this.didAutoConvert) {
                this.didAutoConvert = true;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => {
                    const targetAccountId = this.state?.existingAccountId || null;
                    this.runConvert(targetAccountId);
                }, 0);
            } else if (this.requiresGstContactApproval && !this.didAutoSubmit && !this.isSubmitted && !this.isApproved) {
                // New condition: GST + new contact details + existing account
                this.didAutoSubmit = true;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => this.autoSubmit('GST with new contact details'), 0);
            } else if (this.requiresUnregisteredApproval && !this.didAutoSubmit && !this.isSubmitted && !this.isApproved) {
                this.didAutoSubmit = true;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => this.autoSubmit('unregistered business'), 0);
            } else if (this.requiresGstApproval && !this.didAutoSubmit && !this.isSubmitted && !this.isApproved) {
                this.didAutoSubmit = true;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => this.autoSubmit('new GST'), 0);
            } else if (this.hasExistingMatch && !this.didAutoConvert) {
                this.didAutoConvert = true;
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                setTimeout(() => {
                    this.runConvert(this.state.existingAccountId);
                }, 0);
            }
        }
    }

    get status() {
        return (this.state && this.state.approvalStatus) || '';
    }
    get isSubmitted() {
        return this.status === 'Submitted';
    }
    get isApproved() {
        return this.status === 'Approved';
    }
    get isRejected() {
        return this.status === 'Rejected';
    }
    get isBlank() {
        return !this.isSubmitted && !this.isApproved && !this.isRejected;
    }
    get isConverted() {
        return this.state?.isConverted === true;
    }
    get hasConvertedOpportunity() {
        return !!this.state?.convertedOpportunityId;
    }
    get convertedOpportunityName() {
        return this.state?.convertedOpportunityName || 'Opportunity';
    }
    get convertedAccountName() {
        return this.state?.convertedAccountName || 'Account';
    }
    get convertedAccountId() {
        return this.state?.convertedAccountId || '';
    }
    get convertedContactId() {
        return this.state?.convertedContactId || '';
    }
    get convertedContactName() {
        return this.state?.convertedContactName || 'Contact';
    }
    get hasConvertedContact() {
        return !!this.state?.convertedContactId;
    }
    get hasExistingMatch() {
        return !!(this.state && this.state.existingAccountId && !this.state.isConverted);
    }
    get hasNewGst() {
        return !!(this.state && this.state.hasGST && !this.state.isConverted);
    }
    get isUnregistered() {
        return this.state?.isUnregistered === true;
    }
    get requiresUnregisteredApproval() {
        return this.isUnregistered && !this.state?.requiresGstContactApproval && !this.hasExistingMatch;
    }
    get requiresGstApproval() {
        return this.hasNewGst && !this.isUnregistered && !this.hasExistingMatch && !this.state?.requiresGstContactApproval;
    }
    get requiresGstContactApproval() {
        // GST + new contact details + existing account = requires approval
        return this.state?.requiresGstContactApproval === true && this.hasExistingMatch;
    }
    get hasNewContactDetails() {
        return this.state?.hasNewContactDetails === true;
    }
    get matchedAccountName() {
        return this.state?.existingAccountName || 'Matched Account';
    }
    get hasExistingContactMatch() {
        return !!this.state?.existingContactId;
    }
    get matchedContactName() {
        return this.state?.existingContactName || 'Matched Contact';
    }
    get showUnregisteredApprovalMessage() {
        return this.isUnregistered && this.isSubmitted && !this.isApproved && !this.requiresGstContactApproval;
    }
    get showNewGstApprovalMessage() {
        return this.requiresGstApproval && this.isSubmitted && !this.isApproved && !this.requiresGstContactApproval;
    }
    get showGstContactApprovalMessage() {
        return this.requiresGstContactApproval && this.isSubmitted && !this.isApproved;
    }
    get showExistingMatchMessage() {
        return this.hasExistingMatch && !this.isApproved && !this.isSubmitted && !this.requiresUnregisteredApproval && !this.requiresGstApproval;
    }
    get showApprovalSummary() {
        return this.isSubmitted || this.isApproved;
    }

    async handleConvertExisting() {
        await this.runConvert(this.state?.existingAccountId || null);
    }

    async handleConvertNew() {
        await this.runConvert(null);
    }

    async runConvert(accountId) {
        this.isLoading = true;
        try {
            const accId = await convertLead({ leadId: this.recordId, existingAccountId: accountId });
            const refreshedState = await getLeadState({ leadId: this.recordId });
            this.state = refreshedState;

            this.dispatchEvent(new ShowToastEvent({
                title: 'Lead Converted',
                message: refreshedState?.convertedOpportunityName
                    ? `Converted to Opportunity ${refreshedState.convertedOpportunityName}`
                    : `Converted to Account ${accId}`,
                variant: 'success'
            }));
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(() => {
                this.navigateToConvertedRecord(accId);
            }, 800);
        } catch (e) {
            // eslint-disable-next-line no-console
            console.error(e);
            const msg = this.getErrorMessage(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Conversion Failed',
                message: msg,
                variant: 'error',
                mode: 'sticky'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    async autoSubmit(reason) {
        this.isLoading = true;
        try {
            await submitForApproval({ leadId: this.recordId });
            let msg = 'Your lead has been sent for approval.';
            if (reason === 'unregistered business') {
                msg = 'Your lead has been sent for approval due to unregistered business.';
            } else if (reason === 'new GST') {
                msg = 'Your lead has been sent for approval due to new GST.';
            } else if (reason === 'GST with new contact details') {
                msg = 'Your lead has been sent for approval due to GST with new contact details for an existing account.';
            }
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submitted',
                message: msg,
                variant: 'success'
            }));
            await this.refreshState();
        } catch (e) {
            // eslint-disable-next-line no-console
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submit Failed',
                message: this.getErrorMessage(e),
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    async handleSubmitForApproval() {
        this.isLoading = true;
        try {
            await submitForApproval({ leadId: this.recordId });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submitted',
                message: 'Lead submitted for approval',
                variant: 'success'
            }));
            await this.refreshState();
        } catch (e) {
            // eslint-disable-next-line no-console
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submit Failed',
                message: this.getErrorMessage(e),
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    async handleReset() {
        this.isLoading = true;
        try {
            await resetApprovalStatus({ leadId: this.recordId });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Reset',
                message: 'Approval status cleared',
                variant: 'success'
            }));
            await this.refreshState();
        } catch (e) {
            // eslint-disable-next-line no-console
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Reset Failed',
                message: this.getErrorMessage(e),
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    navigateToConvertedRecord(fallbackAccountId) {
        if (this.state?.convertedOpportunityId) {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: {
                    recordId: this.state.convertedOpportunityId,
                    objectApiName: 'Opportunity',
                    actionName: 'view'
                }
            });
            return;
        }

        if (fallbackAccountId) {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: {
                    recordId: fallbackAccountId,
                    objectApiName: 'Account',
                    actionName: 'view'
                }
            });
        }
    }

    getErrorMessage(e) {
        if (!e) return 'Unknown error';

        // AuraHandledException from Apex always comes through e.body.message
        if (e.body && e.body.message) {
            return e.body.message;
        }

        // Fallback for field/page errors (DML exceptions)
        if (e.body) {
            if (Array.isArray(e.body.pageErrors) && e.body.pageErrors.length) {
                return e.body.pageErrors.map(pe => pe.message).join('; ');
            }
            if (e.body.fieldErrors && typeof e.body.fieldErrors === 'object') {
                const msgs = [];
                Object.keys(e.body.fieldErrors).forEach(field => {
                    (e.body.fieldErrors[field] || []).forEach(item => msgs.push(item.message));
                });
                if (msgs.length) return msgs.join('; ');
            }
        }

        if (e.message) return e.message;

        return 'Unknown error';
    }
}