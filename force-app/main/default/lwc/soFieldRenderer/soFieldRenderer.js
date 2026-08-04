import { LightningElement, api } from 'lwc';

export default class SoFieldRenderer extends LightningElement {
    @api fieldDef;
    @api soRecord;
    @api isReadOnly = false; // passed from soTabGeneric → soTabSetup.isViewMode

    // ── Value: supports dot-notation e.g. Account.Name ───────────────────────

    get value() {
        if (!this.fieldDef || !this.soRecord) return null;
        try {
            const parts = (this.fieldDef.fieldApiName || '').split('.');
            let cur = this.soRecord;
            for (const p of parts) {
                if (cur === null || cur === undefined) return null;
                cur = cur[p];
            }
            return cur;
        } catch (e) { return null; }
    }

    // ── Visibility: equals / not_blank / in / not_equals ─────────────────────

    get isVisible() {
        if (!this.fieldDef || !this.fieldDef.isActive) return false;
        const ctrl = this.fieldDef.visibilityConditionField;
        if (!ctrl) return true;

        const cv      = this.fieldDef.visibilityConditionValue;
        const op      = this.inferOperator(cv);
        // Support dot-path traversal for relationship fields e.g. Quote.Is_IQ_OQ__c
        // Resolve dot-path (e.g. Quote.IQ_OQ__c) directly — no helper needed
        const current = this.soRecord
            ? String(ctrl).split('.').reduce((obj, k) => (obj != null ? obj[k] : null), this.soRecord)
            : null;
        const curStr  = (current === null || current === undefined) ? '' : String(current).trim();

        switch (op) {
            case 'not_blank':
                return current !== null && current !== undefined && curStr !== '' && current !== false;
            case 'in': {
                const tokens = String(cv || '').split('|').map(s => s.trim()).filter(Boolean);
                return tokens.includes(curStr);
            }
            case 'not_equals':
                return this.normalise(current) !== this.normalise(this.extractConditionValue(cv));
            case 'greater_than':
                return parseFloat(current) > parseFloat(this.extractConditionValue(cv));
            case 'less_than':
                return parseFloat(current) < parseFloat(this.extractConditionValue(cv));
            default: // equals
                return this.normalise(current) === this.normalise(cv);
        }
    }

    inferOperator(val) {
        if (!val) return 'equals';
        const v = String(val).trim().toUpperCase();
        if (v === 'NOT_BLANK' || v === '__NOT_BLANK__' || v === '!BLANK') return 'not_blank';
        if (v === 'NOT_EQUALS' || v === '!=') return 'not_equals';
        if (String(val).startsWith('!=')) return 'not_equals';  // e.g. "!=FC"
        if (String(val).startsWith('>'))   return 'greater_than'; // e.g. ">0"
        if (String(val).startsWith('<'))   return 'less_than';    // e.g. "<10"
        if (String(val).includes('|')) return 'in';
        return 'equals';
    }

    // Extract the actual comparison value from encoded operators like "!=FC", ">0"
    extractConditionValue(cv) {
        if (!cv) return cv;
        if (String(cv).startsWith('!=')) return String(cv).slice(2).trim();
        if (String(cv).startsWith('>'))  return String(cv).slice(1).trim();
        if (String(cv).startsWith('<'))  return String(cv).slice(1).trim();
        return cv;
    }

    normalise(x) {
        if (x === null || x === undefined) return null;
        if (typeof x === 'boolean') return x;
        const n = parseFloat(x);
        if (!isNaN(n) && String(x).trim() !== '') return n;
        return String(x).trim();
    }

    // ── Read-only ────────────────────────────────────────────────────────────

    get isReadonly() {
        // @api isReadOnly from parent (soTabGeneric passes soTabSetup's isViewMode here)
        if (this.isReadOnly) return true;
        // CMT-level read-only flag on the individual field
        if (this.fieldDef && this.fieldDef.isReadOnly) return true;
        // Lock after a certain workflow stage
        const lockCfg  = (this.fieldDef && this.fieldDef.lockAfterStage) ? String(this.fieldDef.lockAfterStage).trim() : '';
        const curStage = this.soRecord ? (this.soRecord.Status || '') : '';
        if (lockCfg && curStage) {
            return lockCfg.split('|').map(s => s.trim()).includes(curStage);
        }
        return false;
    }

    // ── Type detection ───────────────────────────────────────────────────────

    get _fieldType() {
        return ((this.fieldDef && this.fieldDef.fieldType) || 'text').toLowerCase();
    }

    get isPicklist()           { return this._fieldType === 'picklist'; }
    get isDependentPicklist()  { return this.isPicklist && !!(this.fieldDef?.dependentOptionsMap && this.fieldDef?.controllingFieldApiName); }
    // Dependent picklists always render as a combobox (disabled when no controller value).
    // Non-dependent picklists fall back to a text input only when no options were resolved.
    get isPicklistWithOptions(){ return this.isPicklist && (this.isDependentPicklist || this.comboboxOptions.length > 0); }
    get isPicklistNoOptions()  { return this.isPicklist && !this.isDependentPicklist && this.comboboxOptions.length === 0; }
    get comboboxDisabled()     { return this.isDependentPicklist && this.comboboxOptions.length === 0; }
    get isTextarea()           { return this._fieldType === 'textarea'; }
    get isCheckbox()           { return this._fieldType === 'checkbox'; }
    get isStandardInput()      { return !this.isPicklist && !this.isTextarea && !this.isCheckbox; }

    // Safe string for formatted-text (booleans, numbers, nulls → string)
    get valueAsString() {
        const v = this.value;
        if (v === null || v === undefined) return '';
        if (typeof v === 'boolean') return v ? 'Yes' : 'No';
        return String(v);
    }

    get type() {
        switch (this._fieldType) {
            case 'number':
            case 'currency': return 'number';
            case 'date':     return 'date';
            case 'email':    return 'email';
            case 'phone':    return 'tel';
            case 'url':      return 'url';
            default:         return 'text';
        }
    }

    // ── Picklist options — respects dependent picklist relationships ──────────
    // If fieldDef.dependentOptionsMap exists, filter by the current controlling
    // field value in soRecord. Only valid combinations reach the combobox —
    // so an invalid value can never reach saveOrderFields.
    get comboboxOptions() {
        const depMap      = this.fieldDef?.dependentOptionsMap;
        const ctrlApiName = this.fieldDef?.controllingFieldApiName;
        const allOptions  = Array.isArray(this.fieldDef?.options) ? this.fieldDef.options : [];

        if (depMap && ctrlApiName) {
            const ctrlValue = this.soRecord ? this.soRecord[ctrlApiName] : null;
            if (ctrlValue && depMap[ctrlValue]) {
                return depMap[ctrlValue].map(v => ({ label: v, value: v }));
            }
            // Controlling value not yet selected, or country has no dependent
            // states. Return [] so the field stays empty until a valid
            // controller value is picked (standard SF behavior).
            return [];
        }

        // Regular (non-dependent) picklist
        return allOptions.map(v => ({ label: v, value: v }));
    }

    // ── Misc ─────────────────────────────────────────────────────────────────

    get isRequired() { return !!(this.fieldDef && this.fieldDef.isMandatory); }

    // ── Min / Max for number fields ─────────────────────────────────────────
    // Duration fields (Warranty/AMC) are 1–15 years (old component had options 1–15).
    // Period of PBG is also a number — no explicit max in old component, leaving 15.
    get minValue() {
        const api = this.fieldDef?.fieldApiName || '';
        if (api.includes('Duration') || api === 'Period_of_PBG__c') return 1;
        return null;
    }
    get maxValue() {
        const api = this.fieldDef?.fieldApiName || '';
        if (api.includes('Duration') || api === 'Period_of_PBG__c') return 15;
        return null;
    }
    get rangeOverflowMessage() {
        const max = this.maxValue;
        if (max == null) return null;
        return `Maximum allowed value is ${max} years`;
    }
    get rangeUnderflowMessage() {
        const min = this.minValue;
        if (min == null) return null;
        return `Minimum allowed value is ${min} year`;
    }
    get label()      { return this.fieldDef?.label || this.fieldDef?.fieldApiName; }

    // ── Native inline validation (called by soTabGeneric.reportValidity) ────

    @api
    reportValidity() {
        // Check all editable lightning inputs/comboboxes inside this component
        let valid = true;
        const selectors = [
            'lightning-input',
            'lightning-combobox',
            'lightning-textarea'
        ];
        selectors.forEach(sel => {
            this.template.querySelectorAll(sel).forEach(el => {
                if (typeof el.reportValidity === 'function') {
                    if (!el.reportValidity()) valid = false;
                }
            });
        });
        return valid;
    }

    // ── Change handler ───────────────────────────────────────────────────────

    handleChange(event) {
        const apiName = this.fieldDef?.fieldApiName;
        let newVal;
        if (event.target?.type === 'checkbox') {
            newVal = event.target.checked;
        } else if (event.detail?.value !== undefined) {
            // lightning-combobox / lightning-input fire via event.detail.value
            newVal = event.detail.value;
        } else {
            newVal = event.target?.value;
        }

        this.dispatchEvent(new CustomEvent('fieldchange', {
            detail: { apiName, value: newVal },
            bubbles: true, composed: true
        }));

        // Immediate save for BOM_Confirmed__c
        if (apiName === 'BOM_Confirmed__c') {
            this.dispatchEvent(new CustomEvent('tabsave', {
                detail: { fieldMap: { BOM_Confirmed__c: newVal } },
                bubbles: true, composed: true
            }));
        }
    }
}