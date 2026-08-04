import { LightningElement, api } from 'lwc';

export default class SoTabHost extends LightningElement {
    // Called by the orchestrator's top-bar Save button
    @api
    save() {
        // Find whichever tab component is currently rendered and call its handleSave
        const selectors = [
            'c-so-tab-setup', 'c-so-tab-bom', 'c-so-tab-foc',
            'c-so-tab-approvals', 'c-so-tab-finance', 'c-so-tab-logistics',
            'c-so-tab-checklist', 'c-so-tab-documents', 'c-so-tab-summary',
            'c-so-tab-finalize'
        ];
        for (const sel of selectors) {
            const el = this.template.querySelector(sel);
            if (el && typeof el.handleSave === 'function') {
                el.handleSave();
                return;
            }
        }
    }

    @api
    getDraftValues() {
        const selectors = [
            'c-so-tab-setup', 'c-so-tab-bom', 'c-so-tab-foc',
            'c-so-tab-approvals', 'c-so-tab-finance', 'c-so-tab-logistics',
            'c-so-tab-checklist', 'c-so-tab-documents', 'c-so-tab-summary',
            'c-so-tab-finalize'
        ];
        for (const sel of selectors) {
            const el = this.template.querySelector(sel);
            if (el && typeof el.getDraftValues === 'function') {
                return el.getDraftValues() || {};
            }
        }
        return {};
    }
 
    @api componentName;
    @api fieldConfig    = [];
    @api soRecord;
    @api isLocked       = false;
    @api isReadOnly     = false;
    @api approvalState;
    @api orderItems     = [];
    @api focItems       = [];
    @api bomColumns     = [];
    @api gateConditions = []; // passed through to soTabFinalize only

    get _key() {
        const raw = (this.componentName || '').trim();
        const noNs = raw.startsWith('c:') || raw.startsWith('c/')
            ? raw.replace(/^c[:/]/, '')
            : raw;
        return noNs.replace(/_/g, '').toLowerCase();
    }

    matches(...keys) {
        const k = this._key;
        return keys.some(key => k === key.toLowerCase());
    }

    // Matches for each of the 10 tabs
    // Accepts both the short alias and the CMT Tab_Key__c value
    get isSetup()        { return this.matches('sotabsetup',     'setup'); }
    get isBom()          { return this.matches('sotabbom',       'bom'); }
    get isFoc()          { return this.matches('sotabfoc',       'foc'); }
    get isCommission()   { return this.matches('sotabapprovals', 'commission'); }
    get isProfitability(){ return this.matches('sotabfinance',   'profitability'); }
    get isProcurement()  { return this.matches('sotablogistics', 'procurement'); }
    get isDispatch()     { return this.matches('sotabchecklist', 'dispatch'); }
    get isInstallation() { return this.matches('sotabdocuments', 'installation'); }
    get isPayment()      { return this.matches('sotabsummary',   'payment'); }
    get isCompleted()    { return this.matches('sotabfinalize',  'completed', 'finalize', 'finalise'); }
}