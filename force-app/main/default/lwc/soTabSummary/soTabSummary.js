import { LightningElement, api, track } from 'lwc';

const FMT_INR = (n) => {
    const v = parseFloat(n);
    if (isNaN(v)) return '—';
    return '₹' + v.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
};

export default class SoTabSummary extends LightningElement {
    @api fieldConfig   = [];
    @api soRecord;
    @api isLocked      = false;
    _isReadOnly = false;
    @api
    get isReadOnly() { return this._isReadOnly; }
    set isReadOnly(val) {
        this._isReadOnly = val;
        if (val) this._changed = {};
    }
    @api approvalState;
    @api orderItems    = [];

    @track _changed = {};

    // ── Live record ───────────────────────────────────────────────────────────
    get _live() { return { ...(this.soRecord || {}), ...this._changed }; }

    // ── Payment section ───────────────────────────────────────────────────────
    get paymentStatus()      { return this._live.Payment_Status_SO__c || ''; }
    get isPartiallyReceived(){ return this.paymentStatus === 'Partially Received'; }
    get isReceived()         { return this.paymentStatus === 'Received'; }
    get isPending()          { return this.paymentStatus === 'Pending'; }
    get showFollowupDate()   { return this.isPending || this.isPartiallyReceived; }
    get showCollectionDate() { return this.isReceived; }

    get amountReceived()     { return this._live.Amount_Received__c || ''; }
    get receivedDate()       { return this._live.Payment_Followup_Date__c || ''; }
    get collectionTarget()   { return this._live.Collection_Target_Date__c || ''; }

    // Auto-calculated: Pending = Total - Amount Received
    get pendingAmount() {
        const total    = parseFloat(this.soRecord?.TotalAmount || this.soRecord?.Grand_Total__c) || 0;
        const received = parseFloat(this._live.Amount_Received__c) || 0;
        return Math.max(0, total - received);
    }
    get pendingAmountDisplay() {
        return this.isPartiallyReceived ? FMT_INR(this.pendingAmount) : '—';
    }
    get pendingPct() {
        const total = parseFloat(this.soRecord?.TotalAmount || this.soRecord?.Grand_Total__c) || 0;
        if (!total || !this.isPartiallyReceived) return '—';
        return ((this.pendingAmount / total) * 100).toFixed(1) + '%';
    }

    // Payment status options
    get paymentOptions() {
        return [
            { label: 'Pending',             value: 'Pending' },
            { label: 'Partially Received',  value: 'Partially Received' },
            { label: 'Received',            value: 'Received' }
        ];
    }

    // Banner

    get bannerIcon() {
        if (this.isReceived)          return 'utility:success';
        if (this.isPartiallyReceived) return 'utility:warning';
        if (this.isPending)           return 'utility:clock';
        return 'utility:info';
    }
    get bannerMsg() {
        if (this.isReceived)          return 'Full payment received.';
        if (this.isPartiallyReceived) return 'Partial payment received — pending amount outstanding.';
        if (this.isPending) {
            const hasDate = !!(this._live.Payment_Followup_Date__c);
            return hasDate
                ? `Payment pending — follow-up date: ${this._live.Payment_Followup_Date__c}`
                : 'Payment pending — please set a payment follow-up date.';
        }
        return 'Payment status not yet set.';
    }

    get bannerClass() {
        if (this.isReceived)          return 'status-banner banner--green';
        if (this.isPartiallyReceived) return 'status-banner banner--amber';
        if (this.isPending) {
            const hasDate = !!(this._live.Payment_Followup_Date__c);
            // Once date is set, show amber (informational) not red (error)
            return hasDate ? 'status-banner banner--amber' : 'status-banner banner--red';
        }
        return 'status-banner banner--grey';
    }

    // ── Change handlers ───────────────────────────────────────────────────────
    handleChange(event) {
        const field = event.currentTarget.dataset.field;
        const value = event.detail.value ?? event.target.value;
        if (field) this._changed = { ...this._changed, [field]: value };
    }

    // ── Save ──────────────────────────────────────────────────────────────────
    @api
    handleSave() {
        const live   = this._live;
        const errors = [];

        if (!live.Payment_Status_SO__c)
            errors.push('Payment Status is required');
        if (this.isPartiallyReceived && !live.Amount_Received__c)
            errors.push('Amount Received is required');
        if (this.showFollowupDate && !live.Payment_Followup_Date__c)
            errors.push('Payment Follow-up Date is required');
        //if (this.showCollectionDate && !live.Collection_Target_Date__c)
            //errors.push('Tentative Date of Receipt of Goods is required');

        if (errors.length) {
            this.dispatchEvent(new CustomEvent('taberror', {
                detail: { message: errors.join(' · ') },
                bubbles: true, composed: true
            }));
            return;
        }

        if (!Object.keys(this._changed).length) return;

        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: { ...this._changed } },
            bubbles: true, composed: true
        }));
        // State cleared by isReadOnly setter on parent confirmation, not here.
    }
}