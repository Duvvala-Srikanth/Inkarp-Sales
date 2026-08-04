import { LightningElement, api, track } from 'lwc';
import getLeadState from '@salesforce/apex/LeadConvertController.getLeadState';
import createAccountAndContact from '@salesforce/apex/StageLeadPreparationService.createAccountAndContact';
import submitForApproval from '@salesforce/apex/LeadConvertController.submitForApproval';
import resetApprovalStatus from '@salesforce/apex/LeadConvertController.resetApprovalStatus';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class LeadStagePreparationAction extends LightningElement {
    _recordId;
    @track state;
    isLoading = true;
    errorMessage;
    progressMessage = '';

    didAutoSubmit = false;
    didAutoPrepare = false;

    @api
    get recordId() {
        return this._recordId;
    }

    set recordId(value) {
        const normalizedValue = value || undefined;
        const hasChanged = normalizedValue !== this._recordId;
        this._recordId = normalizedValue;

        if (hasChanged && this._recordId) {
            this.loadState();
        }
    }

    connectedCallback() {
        if (this.recordId) {
            this.loadState();
        } else {
            this.isLoading = false;
        }
    }

    async loadState() {
        if (!this.recordId) {
            this.isLoading = false;
            return;
        }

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
        if (!this.isApplicable || this.isConverted) {
            return;
        }

        if (this.isApproved && !this.didAutoPrepare && !this.hasPreparedContact) {
            this.didAutoPrepare = true;
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(() => this.prepareAccountAndContact(), 0);
        } else if (this.hasExistingMatch && !this.didAutoPrepare && !this.hasPreparedContact) {
            this.didAutoPrepare = true;
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(() => this.prepareAccountAndContact(), 0);
        } else if (this.requiresApproval && !this.didAutoSubmit && !this.isSubmitted && !this.isApproved) {
            this.didAutoSubmit = true;
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(() => this.autoSubmit(this.approvalReason), 0);
        }
    }

    get status() {
        return (this.state && this.state.approvalStatus) || '';
    }
    get leadStatus() {
        return this.state?.leadStatus || '';
    }
    get isApplicable() {
        return this.state?.isStagePreparationStatus === true;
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
    get isConverted() {
        return this.state?.isConverted === true;
    }
    get hasGST() {
        return this.state?.hasGST === true;
    }
    get hasExistingMatch() {
        return !!(this.state?.existingAccountId && !this.state?.isConverted);
    }
    get hasNewGst() {
        return !!(this.hasGST && !this.hasExistingMatch && !this.state?.isConverted);
    }
    get isUnregistered() {
        return this.state?.isUnregistered === true || !this.hasGST;
    }
    get requiresApproval() {
        return this.isUnregistered || this.hasNewGst;
    }
    get approvalReason() {
        return this.isUnregistered ? 'unregistered business' : 'new GST';
    }
    get hasPreparedContact() {
        return !!this.state?.preparedContactId;
    }
    get preparedAccountName() {
        return this.state?.existingAccountName || 'Matched Account';
    }
    get preparedContactName() {
        return this.state?.preparedContactName || 'Matched Contact';
    }
    get showApprovedNotice() {
        return this.isApproved && !this.hasPreparedContact;
    }
    get showPreparedSummary() {
        return this.hasPreparedContact;
    }
    get showApprovalSummary() {
        return this.isSubmitted || this.showApprovedNotice;
    }

    async autoSubmit(reason) {
        this.isLoading = true;
        this.progressMessage = 'Submitting lead for approval...';
        try {
            await submitForApproval({ leadId: this.recordId });
            const message = reason === 'unregistered business'
                ? 'Lead submitted for approval because no GST is available.'
                : 'Lead submitted for approval because this GST does not match an existing account.';
            this.dispatchEvent(new ShowToastEvent({
                title: 'Submitted',
                message,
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
            this.progressMessage = '';
            this.isLoading = false;
        }
    }

    async prepareAccountAndContact() {
        this.isLoading = true;
        this.progressMessage = this.hasExistingMatch
            ? 'Preparing contact against the matched account...'
            : 'Preparing account and contact...';
        try {
            const result = await createAccountAndContact({ leadId: this.recordId });
            const accountName = result?.accountName || 'the matched account';
            const contactName = result?.contactName || 'the matched contact';
            this.state = {
                ...this.state,
                existingAccountId: result?.accountId || this.state?.existingAccountId,
                existingAccountName: accountName,
                preparedContactId: result?.contactId || this.state?.preparedContactId,
                preparedContactName: contactName
            };
            this.dispatchEvent(new ShowToastEvent({
                title: 'Records Prepared',
                message: `Account ${accountName} and Contact ${contactName} are ready for this lead.`,
                variant: 'success'
            }));
        } catch (e) {
            // eslint-disable-next-line no-console
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Preparation Failed',
                message: this.getErrorMessage(e),
                variant: 'error',
                mode: 'sticky'
            }));
        } finally {
            this.progressMessage = '';
            this.isLoading = false;
        }
    }

    async handleSubmitForApproval() {
        await this.autoSubmit(this.approvalReason);
    }

    async handleReset() {
        this.isLoading = true;
        this.progressMessage = 'Resetting approval status...';
        try {
            await resetApprovalStatus({ leadId: this.recordId });
            this.didAutoSubmit = false;
            this.didAutoPrepare = false;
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
            this.progressMessage = '';
            this.isLoading = false;
        }
    }

    getErrorMessage(e) {
        if (!e) return 'Unknown error';

        if (e.body && e.body.message) {
            return e.body.message;
        }

        if (e.body) {
            if (Array.isArray(e.body.pageErrors) && e.body.pageErrors.length) {
                return e.body.pageErrors.map((pe) => pe.message).join('; ');
            }
            if (e.body.fieldErrors && typeof e.body.fieldErrors === 'object') {
                const msgs = [];
                Object.keys(e.body.fieldErrors).forEach((field) => {
                    (e.body.fieldErrors[field] || []).forEach((item) => msgs.push(item.message));
                });
                if (msgs.length) return msgs.join('; ');
            }
        }

        if (e.message) return e.message;

        return 'Unknown error';
    }
}