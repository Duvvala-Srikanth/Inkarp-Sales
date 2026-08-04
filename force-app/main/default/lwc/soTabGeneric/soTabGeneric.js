import { LightningElement, api, track } from 'lwc';

const FULL_WIDTH_TYPES  = new Set(['textarea', 'url', 'email']);
const FULL_WIDTH_COL    = 'slds-col slds-size_1-of-1 slds-p-vertical_x-small';
const HALF_WIDTH_COL    = 'slds-col slds-size_1-of-1 slds-medium-size_1-of-2 slds-p-vertical_x-small';

// These two sections are always rendered side-by-side when both are present
const ADDRESS_SECTIONS  = new Set(['Billing address', 'Shipping address']);

// Sections that use paired 2-column layout:
// left col = Yes/No toggle, right col = its dependent detail field
const PAIRED_SECTIONS   = new Set(['Commercial add-ons']);

export default class SoTabGeneric extends LightningElement {
    @api fieldConfig = [];
    @api soRecord;
    @api isLocked    = false;
    @api approvalState;

    // Tracks unsaved field changes within this edit session so visibility
    // conditions react immediately (e.g. Payment Terms → CAD shows bank fields)
    @track _pending = {};
    _isReadOnly = false;

    // Reset pending when parent flips isReadOnly back to true (Cancel or after Save)
    @api
    get isReadOnly() { return this._isReadOnly; }
    set isReadOnly(val) {
        this._isReadOnly = val;
        if (val) this._pending = {}; // clear drafts on cancel/save
    }

    // Merged view: saved record + any unsaved changes in this session
    get liveRecord() {
        return this.soRecord ? { ...this.soRecord, ...this._pending } : this.soRecord;
    }

    get hasFields() {
        return Array.isArray(this.fieldConfig) && this.fieldConfig.length > 0;
    }

    // ── Section grouping (insertion-order, no alpha sort) ─────────────────────

    // ── Visibility check — mirrors soFieldRenderer.isVisible ─────────────────
    // Used to skip rendering sections whose every field is currently hidden.
    // This prevents blank section headers when e.g. Port and Shipment fields
    // are all conditionally hidden because PO Terms is not CIP/CIF.
    _isFieldVisible(f) {
        const ctrl = f.visibilityConditionField;
        if (!ctrl) return true;  // no condition → always visible

        const cv      = f.visibilityConditionValue;
        const live    = this.liveRecord || {};
        const current = String(ctrl).split('.')
            .reduce((obj, k) => (obj != null ? obj[k] : null), live);
        const curStr  = (current == null) ? '' : String(current).trim();

        // Operator inference (matches soFieldRenderer logic)
        const vUp = String(cv || '').trim().toUpperCase();
        if (vUp === 'NOT_BLANK' || vUp === '!BLANK')      return curStr !== '' && current !== false && current != null;
        if (vUp === 'NOT_EQUALS' || vUp === '!=')         return curStr !== String(cv || '').trim();
        // Support !=VALUE encoding (e.g. !=FC means visible when field !== FC)
        if (String(cv || '').startsWith('!='))            return curStr !== String(cv).slice(2).trim();
        // Support >N and <N numeric comparisons (e.g. >0 means visible when field > 0)
        if (String(cv || '').startsWith('>'))             return parseFloat(current) > parseFloat(String(cv).slice(1).trim());
        if (String(cv || '').startsWith('<'))             return parseFloat(current) < parseFloat(String(cv).slice(1).trim());
        if (String(cv || '').includes('|')) {
            const tokens = String(cv).split('|').map(s => s.trim());
            return tokens.includes(curStr);
        }
        // Default: equals
        return curStr === String(cv || '').trim();
    }

    _buildSections(fields) {
        const order  = [];
        const groups = {};
        (fields || []).forEach(f => {
            const key = (f.sectionGroup?.trim()) || 'General';
            if (!groups[key]) { groups[key] = []; order.push(key); }
            const ftype    = (f.fieldType || '').toLowerCase();
            const fullWidth = FULL_WIDTH_TYPES.has(ftype);
            groups[key].push({ ...f, _colClass: fullWidth ? FULL_WIDTH_COL : HALF_WIDTH_COL });
        });
        return order.map(name => ({ name, fields: groups[name] }));
    }

    // Regular sections (excludes address pair, paired sections, and empty sections)
    get regularSections() {
        const all           = this._buildSections(this.fieldConfig);
        const hasBothAddr   = all.some(s => s.name === 'Billing address') &&
                              all.some(s => s.name === 'Shipping address');
        return all.filter(s => {
            if (PAIRED_SECTIONS.has(s.name)) return false;
            if (hasBothAddr && ADDRESS_SECTIONS.has(s.name)) return false;
            // Hide the section entirely if every field inside is currently invisible
            // (e.g. Port and Shipment when PO Terms is not CIP/CIF)
            const anyVisible = s.fields.some(f => this._isFieldVisible(f));
            if (!anyVisible) return false;
            return true;
        });
    }

    // Address pair (only populated when both billing + shipping are present)
    get addressPair() {
        const all = this._buildSections(this.fieldConfig);
        const billing  = all.find(s => s.name === 'Billing address');
        const shipping = all.find(s => s.name === 'Shipping address');
        if (billing && shipping) return [billing, shipping];
        return null;
    }

    get hasAddressPair() { return !!(this.addressPair); }

    // ── Commercial add-ons paired rows ────────────────────────────────────────
    // Groups fields into rows: [toggleField, ...dependentFields]
    // e.g. [Additional_Warranty__c, Warranty_Duration__c] as one row
    get pairedSections() {
        const all = this._buildSections(this.fieldConfig);
        return all
            .filter(s => {
                if (!PAIRED_SECTIONS.has(s.name)) return false;
                // Hide paired section entirely if every field is invisible
                return s.fields.some(f => this._isFieldVisible(f));
            })
            .map(s => ({
                name:  s.name,
                rows:  this._buildPairedRows(s.fields)
            }));
    }

    _buildPairedRows(fields) {
        // A "root" field has no visibilityConditionField → it's the toggle (Yes/No)
        // Fields that have a visibilityConditionField → they're dependents of that toggle
        const roots = fields.filter(f => !f.visibilityConditionField);
        const deps  = fields.filter(f =>  f.visibilityConditionField);

        return roots.map(root => {
            const children = deps.filter(d => d.visibilityConditionField === root.fieldApiName);
            return { key: root.fieldApiName, toggle: root, details: children };
        });
    }

    get hasPairedSections() { return this.pairedSections.length > 0; }

    // ── Native validation ─────────────────────────────────────────────────────

    @api
    reportValidity() {
        let ok = true;
        this.template.querySelectorAll('c-so-field-renderer').forEach(r => {
            if (typeof r.reportValidity === 'function' && !r.reportValidity()) ok = false;
        });
        return ok;
    }

    // ── Field change — track locally for live visibility, then bubble up ────────
    handleFieldChange(event) {
        const { apiName, value } = event.detail || {};
        if (apiName) {
            // Keep _pending up to date so visibility conditions react immediately
            this._pending = { ...this._pending, [apiName]: value };
        }
        this.dispatchEvent(new CustomEvent('fieldchange', {
            detail: event.detail,
            bubbles: true,
            composed: true
        }));
    }
}