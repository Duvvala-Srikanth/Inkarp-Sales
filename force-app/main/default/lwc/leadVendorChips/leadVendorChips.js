import { LightningElement, api, wire, track } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getExistingSelections from '@salesforce/apex/LeadVendorLookupController.getExistingSelections';

export default class LeadVendorChips extends LightningElement {

    /** Populated automatically when placed on a Lead record page */
    @api recordId;

    /** Array<{ vendorName: string, productNames: string[] }> */
    @track items     = [];
    @track isLoading = true;

    // Store wire result for refreshApex
    wiredResult;

    // ── Wire ────────────────────────────────────────────────────────────

    @wire(getExistingSelections, { leadId: '$recordId' })
    wiredExisting(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            const list = [];
            for (const rv of data) {
                // Read only leaf string values from the proxy — never assign the proxy object itself
                const vendorName = (rv.Account__r && rv.Account__r.Name)
                    ? rv.Account__r.Name
                    : 'Vendor';

                const productNames = (rv.Products_of_Interest__c || '')
                    .split(',')
                    .map(s => s.trim())
                    .filter(Boolean);

                list.push({ vendorName, productNames });
            }
            this.items     = list;
            this.isLoading = false;
        } else if (error) {
            this.items     = [];
            this.isLoading = false;
            console.error('[leadVendorChips] error loading selections', error);
        }
    }

    // ── Computed ────────────────────────────────────────────────────────

    get hasItems() {
        return this.items.length > 0;
    }

    // ── Public API ──────────────────────────────────────────────────────

    @api
    async refresh() {
        this.isLoading = true;
        try {
            if (!this.wiredResult) {
                return;
            }
            await refreshApex(this.wiredResult);
        } catch (error) {
            console.error('[leadVendorChips] error refreshing data', error);
        } finally {
            this.isLoading = false;
        }
    }
}