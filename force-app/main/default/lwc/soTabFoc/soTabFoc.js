import { LightningElement, api, track } from 'lwc';
import stampFocSalesOrder from '@salesforce/apex/SalesOrderManagerCtrl.stampFocSalesOrder';

export default class SoTabFoc extends LightningElement {
    @api fieldConfig   = [];
    @api soRecord;
    @api isLocked      = false;
    @api isReadOnly    = false;  // LWC1503: must default false
    @api approvalState;
    @api orderItems    = [];
    @api focItems      = [];

    @track _stamping   = false;

    // ── Auto-stamp on load ────────────────────────────────────────────────────
    // As soon as this tab renders, update Sales_Order__c = orderId on any FOC
    // records from the linked Quote that don't yet have the Order stamped.
    // Idempotent: Apex only updates WHERE Sales_Order__c = null.

    connectedCallback() {
        const orderId      = this.soRecord?.Id;
        const hasUnstamped = (this.focItems || []).some(f => !f.Sales_Order__c);
        if (!orderId || !hasUnstamped) return;

        this._stamping = true;
        stampFocSalesOrder({ orderId })
            .then(count => {
                this._stamping = false;
                if (count > 0) {
                    // Signal orchestrator to re-fetch data (no field save needed)
                    this.dispatchEvent(new CustomEvent('tabsave', {
                        detail: { _refreshOnly: true },
                        bubbles: true, composed: true
                    }));
                }
            })
            .catch(err => {
                this._stamping = false;
                console.error('stampFocSalesOrder error', err);
                // Non-blocking — FOC rows still show from the Quote query
            });
    }

    get alwaysTrue()  { return true; }

    // FOC content is read-only — Save just advances the stage with no field changes
    @api
    handleSave() {
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: {} },
            bubbles: true, composed: true
        }));
    }

    get hasFocItems() {
        return (Array.isArray(this.focItems) ? this.focItems : []).length > 0;
    }

    get totalFocValue() {
        return (Array.isArray(this.focItems) ? this.focItems : []).reduce((sum, item) => {
            const value = parseFloat(item?.Value__c);
            return sum + (Number.isNaN(value) ? 0 : value);
        }, 0);
    }

    get totalFocValueFmt() {
        return new Intl.NumberFormat('en-IN', {
            style: 'currency',
            currency: 'INR',
            minimumFractionDigits: 2,
            maximumFractionDigits: 2
        }).format(this.totalFocValue);
    }

    get rows() {
        return (Array.isArray(this.focItems) ? this.focItems : []).map(r => {
            const isInkarp = !!r.Inkarp_FOC__c;
            const pm       = r.Product_Manager_Approval_Status__c || 'Pending';
            const links    = Array.isArray(r.ContentDocumentLinks) ? r.ContentDocumentLinks : [];
            const pdfLink  = links.find(l => (l.ContentDocument?.FileType || '').toUpperCase() === 'PDF');
            const docId    = pdfLink?.ContentDocumentId;
            return {
                key:           r.Id,
                brand:         r.Brand__c,
                description:   r.Description__c,
                qty:           r.Quantity__c,
                value:         r.Value__c,
                typeLabel:     isInkarp ? 'Inkarp' : 'Third Party',
                typeClass:     isInkarp ? 'badge-inkarp' : 'badge-thirdparty',
                // pm,
                // pmClass:       pm === 'Approved' ? 'slds-badge slds-theme_success'
                //              : pm === 'Rejected' ? 'slds-badge slds-theme_error'
                //              : 'slds-badge',
                attachUrl:     docId ? `/sfc/servlet.shepherd/document/download/${docId}` : null,
                showAttachment: !isInkarp && !!docId
            };
        });
    }
}