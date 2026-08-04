import { LightningElement, api, track } from 'lwc';

export default class SoTabApprovals extends LightningElement {
    @api fieldConfig   = [];
    @api soRecord;
    @api isLocked      = false;
    @api approvalState;

    _isReadOnly = false;
    @track _changedFields = {};

    @api
    get isReadOnly() { return this._isReadOnly; }
    set isReadOnly(val) {
        this._isReadOnly = val;
        if (val) this._changedFields = {};
    }

    get liveRecord() {
        return { ...(this.soRecord || {}), ...(this._changedFields || {}) };
    }

    @api
    getDraftValues() {
        return { ...(this._changedFields || {}) };
    }

    // ── Profile masking (Commission tab) ─────────────────────────────────────

    get isFinanceProfile() {
        return (this.approvalState && this.approvalState.currentUserProfile === 'Finance');
    }

    get isCommissionApproved() {
        return !!(this.soRecord && this.soRecord.Commission_Approved__c);
    }

    get showBankingBlock() {
        return this.liveRecord.Commission_Payable__c === 'Yes';
    }

    // When approved: hide the input fields entirely, show only banking details read-only
    get showInputFields() {
        return !this.isCommissionApproved;
    }

    get bankingReadOnly() {
        // Banking details are always read-only once approved
        return this.isCommissionApproved;
    }

    // Formula-field masked values (Account_Number_Masked__c / IFSC_Masked__c from org)
    // Fall back to JS masking if formula fields not yet deployed
    get maskedAccountNumber() {
        if (this.soRecord && this.soRecord.Account_Number_Masked__c) return this.soRecord.Account_Number_Masked__c;
        const raw = this.soRecord && this.soRecord.Account_Number__c ? String(this.soRecord.Account_Number__c) : '';
        if (!raw) return '••••••••';
        return raw.slice(0, 2) + '••••••••' + raw.slice(-2);
    }

    get maskedIfsc() {
        if (this.soRecord && this.soRecord.IFSC_Masked__c) return this.soRecord.IFSC_Masked__c;
        const raw = this.soRecord && this.soRecord.IFSC_Code__c ? String(this.soRecord.IFSC_Code__c) : '';
        if (!raw) return '••••••••';
        return raw.slice(0, 4) + '••••';
    }

    // ── Approval banner ───────────────────────────────────────────────────────

    get commissionStatus() {
        return this.approvalState ? (this.approvalState.commissionStatus || 'Not Required') : 'Not Required';
    }

    get bannerTitle() {
        const s = this.commissionStatus;
        if (s === 'Approved')     return 'Commission Approved';
        if (s === 'Rejected')     return 'Commission Rejected';
        if (s === 'Pending')      return 'Commission Approval Pending';
        return 'Commission';
    }

    get bannerMessage() {
        const s = this.commissionStatus;
        if (s === 'Approved') return 'Commission details have been approved and locked.';
        if (s === 'Rejected') return 'Commission was rejected — contact your manager to revise details.';
        if (s === 'Pending')  return 'Awaiting approval. Fields are editable until approval is granted.';
        return '';
    }

    get bannerIcon() {
        const s = this.commissionStatus;
        if (s === 'Approved') return 'utility:success';
        if (s === 'Rejected') return 'utility:error';
        if (s === 'Pending')  return 'utility:warning';
        return 'utility:info';
    }

    get bannerClass() {
        const s = this.commissionStatus;
        if (s === 'Approved') return 'slds-notify slds-notify_alert';
        if (s === 'Rejected') return 'slds-notify slds-notify_alert slds-theme_error';
        if (s === 'Pending')  return 'slds-notify slds-notify_alert slds-theme_warning';
        return 'slds-notify slds-notify_alert slds-theme_info';
    }

    // ── Field accumulator ─────────────────────────────────────────────────────

    handleFieldChange(event) {
        const { apiName, value } = event.detail || {};
        if (apiName) this._changedFields = { ...this._changedFields, [apiName]: value };
    }

    @api
    handleSave() {
        const gen   = this.template.querySelector('c-so-tab-generic');
        const valid = gen ? gen.reportValidity() : true;
        if (!valid) return;

        // PAN validation when Commission = Yes
        const rec    = this.liveRecord;
        if (rec.Commission_Payable__c === 'Yes') {
            const pan = (rec.PAN_Number__c || '').trim();
            const panRegex = /^[A-Z]{5}[0-9]{4}[A-Z]{1}$/;
            if (pan && !panRegex.test(pan)) {
                this.dispatchEvent(new CustomEvent('taberror', {
                    detail: { message: 'PAN Number format is invalid. Expected: 5 letters, 4 digits, 1 letter (e.g. ABCDE1234F)' },
                    bubbles: true, composed: true
                }));
                return;
            }
        }

        if (Object.keys(this._changedFields).length === 0) return;
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: { ...this._changedFields } },
            bubbles: true, composed: true
        }));
        this._changedFields = {};
    }
}