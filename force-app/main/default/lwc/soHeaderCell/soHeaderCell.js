import { LightningElement, api } from 'lwc';

export default class SoHeaderCell extends LightningElement {
    @api fieldDef;
    @api soRecord;
    @api isReadOnly = false;
    @api editing    = false;
    @api editValue  = '';

    get currencyCode() {
        return this.soRecord?.CurrencyIsoCode || 'INR';
    }

    get hasValue() {
        const v = this.fieldDef?._displayValue;
        return v != null && v !== '' && v !== '—';
    }

    // Blank mandatory values show in red italic in view mode
    get valueStyle() {
        const val = this.fieldDef?._displayValue;
        if (this.fieldDef?.isMandatory && (!val || val === '—')) {
            return 'color:#c23934;font-style:italic;';
        }
        return '';
    }

    // Filtered options for dependent picklist; falls back to flat options
    get resolvedOptions() {
        const depMap      = this.fieldDef?.dependentOptionsMap;
        const ctrlApiName = this.fieldDef?.controllingFieldApiName;
        const allOptions  = this.fieldDef?._options || [];

        if (depMap && ctrlApiName) {
            const ctrlVal = this.soRecord ? this.soRecord[ctrlApiName] : null;
            if (ctrlVal && depMap[ctrlVal]) {
                return depMap[ctrlVal].map(v => ({ label: v, value: v }));
            }
            // Controlling value not set → show all options as fallback
            return allOptions.map(v => ({ label: v, value: v }));
        }
        return allOptions.map(v => ({ label: v, value: v }));
    }

    handleOpen(event) {
        this.dispatchEvent(new CustomEvent('openedit', {
            detail: { apiName: event.currentTarget.dataset.apiName },
            bubbles: true, composed: true
        }));
    }

    handleChange(event) {
        const val = event.detail?.value ?? event.target?.value ?? '';
        this.dispatchEvent(new CustomEvent('editchange', { detail: { value: val }, bubbles: true, composed: true }));
    }

    handleSave(event) {
        this.dispatchEvent(new CustomEvent('editsave', {
            detail: { apiName: event.currentTarget.dataset.apiName },
            bubbles: true, composed: true
        }));
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('editcancel', { bubbles: true, composed: true }));
    }
}