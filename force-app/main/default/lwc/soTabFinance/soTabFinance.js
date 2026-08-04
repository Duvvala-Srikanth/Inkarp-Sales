import { LightningElement, api, track } from 'lwc';

const MARGIN_THRESHOLD = 20; // hardcoded per spec (KAN-209)

export default class SoTabFinance extends LightningElement {
    @api fieldConfig   = [];
    @api soRecord;
    @api isLocked      = false;
    @api isReadOnly    = false;
    @api approvalState;
    @api orderItems    = [];

    @track _changedFields = {};

    @api
    getDraftValues() {
        return { ...(this._changedFields || {}) };
    }

    get marginPct() {
        // Use Net_Profit_Pct__c (computed by Margin Calculation) as the primary display.
        // Fall back to the formula-based Margin_Pct__c if Net_Profit_Pct__c not yet set.
        const rec = this.soRecord;
        if (!rec) return null;
        if (rec.Net_Profit_Pct__c != null) return parseFloat(rec.Net_Profit_Pct__c);
        if (rec.Margin_Pct__c     != null) return parseFloat(rec.Margin_Pct__c);
        return null;
    }

    get isNegativeMargin() {
        return this.marginPct !== null && this.marginPct < 0;
    }

    get marginDisplay() {
        if (this.marginPct === null) return '—';
        const pct = Math.abs(this.marginPct) <= 1 ? this.marginPct * 100 : this.marginPct;
        return `${pct.toFixed(1)}%`;
    }

    get marginPctNormalised() {
        if (this.marginPct === null) return null;
        return Math.abs(this.marginPct) <= 1 ? this.marginPct * 100 : this.marginPct;
    }

    get marginStatus() {
        const appr = this.approvalState;
        if (!appr) return 'unknown';
        const s = (appr.marginStatus || '').toLowerCase();
        if (s === 'approved') return 'approved';
        if (s === 'rejected') return 'rejected';
        if (s === 'pending')  return 'pending';
        const pctVal = Math.abs(this.marginPct) <= 1 ? this.marginPct * 100 : this.marginPct;
        if (this.marginPct !== null && pctVal < MARGIN_THRESHOLD && pctVal >= 0) return 'belowThreshold';
        return 'ok';
    }

    get marginStatusLabel() {
        switch (this.marginStatus) {
            case 'approved':       return '✓ Margin approved';
            case 'rejected':       return '✗ Margin rejected — revise costs';
            case 'pending':        return '⏳ Margin approval in progress';
            case 'belowThreshold': return `⚠ Below ${MARGIN_THRESHOLD}% threshold — approval required`;
            default:               return this.isNegativeMargin ? '⚠ Negative margin' : 'Margin within range';
        }
    }

    get marginCardClass() {
        switch (this.marginStatus) {
            case 'approved': return 'margin-card-approved';
            case 'rejected': return 'margin-card-rejected';
            case 'pending':
            case 'belowThreshold': return 'margin-card-warning';
            default: return this.isNegativeMargin ? 'margin-card-rejected' : 'margin-card-approved';
        }
    }

    get marginIcon() {
        switch (this.marginStatus) {
            case 'approved': return 'utility:success';
            case 'rejected': return 'utility:error';
            case 'pending':
            case 'belowThreshold': return 'utility:warning';
            default: return this.isNegativeMargin ? 'utility:error' : 'utility:success';
        }
    }

    handleFieldChange(event) {
        const { apiName, value } = event.detail || {};
        if (apiName) this._changedFields = { ...this._changedFields, [apiName]: value };
    }

    @api
    handleSave() {
        const gen   = this.template.querySelector('c-so-tab-generic');
        const valid = gen ? gen.reportValidity() : true;
        if (!valid) return;
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: { ...this._changedFields } },
            bubbles: true, composed: true
        }));
        this._changedFields = {};
    }
}