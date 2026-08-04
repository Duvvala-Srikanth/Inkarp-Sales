import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getAllVendors from '@salesforce/apex/LeadVendorLookupController.getAllVendors';
import getAllVendorProducts from '@salesforce/apex/LeadVendorLookupController.getAllVendorProducts';
import getExistingSelections from '@salesforce/apex/LeadVendorLookupController.getExistingSelections';

export default class DependentMultiSelectLookup extends LightningElement {
    @api recordId;

    // Data stores
    @track allVendors = [];               // Array<Account>: { Id, Name, BillingCity, Product_Owner__c }
    @track productsByVendor = {};         // Map<VendorAccountId, Array<Product2>>
    @track productById = {};              // Map<Product2.Id, Product2> quick lookup
    @track vendorById = {};               // Map<Account.Id, Account> quick lookup

    // Selection state
    @track selectedVendorIds = [];        // Array<Id>
    @track selectedProducts = [];         // Array<Product2>

    // Search box state
    @track vendorSearchTerm = '';
    @track productSearchTerm = '';

    // UI state
    @track isLoading = false;
    @track isInitialized = false;


    connectedCallback() {
        this.initLoad();
    }

    async initLoad() {
        this.isLoading = true;
        try {
            const promises = [ getAllVendors(), getAllVendorProducts() ];
            if (this.recordId) {
                promises.push(getExistingSelections({ leadId: this.recordId }));
            }
            const results = await Promise.all(promises);
            const vendors = results[0] || [];
            const products = results[1] || [];
            const existing = (this.recordId && results.length >= 3) ? (results[2] || []) : [];

            this.allVendors = vendors;
            // Build vendorById map for quick lookups in template-safe getters
            const vById = {};
            for (const v of vendors) {
                vById[v.Id] = v;
            }
            this.vendorById = vById;

            // Build productsByVendor and productById
            const mapByVendor = {};
            const mapById = {};
            for (const p of products) {
                mapById[p.Id] = p;
                const vId = p.Vendor_Principal__c;
                if (!vId) continue;
                if (!mapByVendor[vId]) {
                    mapByVendor[vId] = [];
                }
                mapByVendor[vId].push(p);
            }
            this.productsByVendor = mapByVendor;
            this.productById = mapById;

            // Prepopulate selections if editing existing Lead
            if (existing.length > 0) {
                const setVendorIds = new Set();
                const listSelectedProducts = [];
                for (const rv of existing) {
                    if (rv.Account__c) {
                        setVendorIds.add(rv.Account__c);
                    }
                    if (rv.Products_of_Interest__c) {
                        const names = rv.Products_of_Interest__c.split(',').map(s => s.trim()).filter(Boolean);
                        // Match names back to products for this vendor
                        if (rv.Account__c && this.productsByVendor[rv.Account__c]) {
                            const prods = this.productsByVendor[rv.Account__c];
                            for (const n of names) {
                                const match = prods.find(x => (x.Name || '').toLowerCase() === n.toLowerCase());
                                if (match && !listSelectedProducts.some(sp => sp.Id === match.Id)) {
                                    listSelectedProducts.push(match);
                                }
                            }
                        }
                    }
                }
                this.selectedVendorIds = Array.from(setVendorIds);
                this.selectedProducts = listSelectedProducts;
            }

            this.isInitialized = true;
            // Publish initial selections after preload (especially for Edit mode)
            this.emitSelections();
        } catch (e) {
            this.showToast('Error loading data', this.normalizeError(e), 'error');
            // Still mark initialized to avoid blocking UI entirely
            this.isInitialized = true;
        } finally {
            this.isLoading = false;
        }
    }

    // Computed: filtered vendors based on search
    get filteredVendors() {
        const kw = (this.vendorSearchTerm || '').toLowerCase();
        if (!kw || kw.length < 2) return [];
        return this.allVendors.filter(v => {
            const name = (v.Name || '').toLowerCase();
            const city = (v.BillingCity || '').toLowerCase();
            return name.includes(kw) || (city && city.includes(kw));
        });
    }

    // Views for template-safe iteration (no function calls in template)

    // Vendors dropdown with selected product counts per vendor
    get filteredVendorViews() {
        const kw = (this.vendorSearchTerm || '').toLowerCase();
        if (!kw || kw.length < 2) return [];
        const filtered = this.allVendors.filter(v => {
            const name = (v.Name || '').toLowerCase();
            const city = (v.BillingCity || '').toLowerCase();
            return name.includes(kw) || (city && city.includes(kw));
        });
        // Decorate with selectedCount for badge
        const countsByVendor = {};
        for (const p of this.selectedProducts) {
            const vid = p.Vendor_Principal__c;
            if (!vid) continue;
            countsByVendor[vid] = (countsByVendor[vid] || 0) + 1;
        }
        return filtered.map(v => ({
            Id: v.Id,
            Name: v.Name,
            BillingCity: v.BillingCity,
            selectedCount: countsByVendor[v.Id] || 0
        }));
    }

    // Selected vendor chips with vendor name resolved
    get selectedVendorViews() {
        const out = [];
        for (const vid of (this.selectedVendorIds || [])) {
            const v = this.vendorById[vid];
            out.push({
                id: vid,
                name: v ? v.Name : 'Vendor'
            });
        }
        return out;
    }

    // Expose current selections for parent form submit/success to persist
    @api
    getSelections() {
        // Group selected products by Vendor_Principal__c
        const vendorProductMap = {};
        for (const p of (this.selectedProducts || [])) {
            const vid = p?.Vendor_Principal__c;
            if (!vid) continue;
            if (!vendorProductMap[vid]) {
                vendorProductMap[vid] = [];
            }
            vendorProductMap[vid].push(p?.Name || '');
        }
        // Build one wrapper per selected vendor
        const result = [];
        for (const vid of (this.selectedVendorIds || [])) {
            const vendor = this.vendorById ? this.vendorById[vid] : null;
            result.push({
                vendorAccountId: vid,
                vendorName: vendor ? vendor.Name : '',
                productNames: vendorProductMap[vid] || []
            });
        }
        return result;
    }

    // Computed: filtered products based on selected vendors and search
    get filteredProducts() {
        // Locked if no vendors selected
        if (!this.selectedVendorIds || this.selectedVendorIds.length === 0) {
            return [];
        }
        const available = [];
        for (const vid of this.selectedVendorIds) {
            const arr = this.productsByVendor[vid] || [];
            for (const p of arr) {
                available.push(p);
            }
        }
        const kw = (this.productSearchTerm || '').toLowerCase();
        if (!kw || kw.length < 2) {
            return available;
        }
        return available.filter(p => {
            const name = (p.Name || '').toLowerCase();
            const cat = (p.Product_Category__c || '').toLowerCase();
            const sub = (p.Product_Sub_Category__c || '').toLowerCase();
            return name.includes(kw) || cat.includes(kw) || sub.includes(kw);
        });
    }

    // UI helpers
    get isProductLocked() {
        return !this.selectedVendorIds || this.selectedVendorIds.length === 0;
    }

    // Broadcast current selections to parent
    emitSelections() {
        try {
            const detail = this.getSelections();
            this.dispatchEvent(new CustomEvent('selectionschange', { detail, bubbles: true, composed: true }));
        } catch (e) {
            // Swallow to avoid UI disruption
        }
    }


    // Handlers - search inputs
    handleVendorSearchChange(event) {
        this.vendorSearchTerm = event.target.value || '';
    }
    handleProductSearchChange(event) {
        this.productSearchTerm = event.target.value || '';
    }

    // Handlers - select from dropdown lists
    handleSelectVendor(event) {
        const vid = event.currentTarget?.dataset?.id;
        if (!vid) return;
        if (!this.selectedVendorIds.includes(vid)) {
            this.selectedVendorIds = [...this.selectedVendorIds, vid];
        }
        // Clear vendor search to collapse list
        this.vendorSearchTerm = '';
        this.emitSelections();
    }

    handleSelectProduct(event) {
        const pid = event.currentTarget?.dataset?.id;
        if (!pid) return;
        const prod = this.productById[pid];
        if (!prod) return;
        if (!this.selectedProducts.some(p => p.Id === pid)) {
            this.selectedProducts = [...this.selectedProducts, prod];
        }
        // Clear product search
        this.productSearchTerm = '';
        this.emitSelections();
    }

    // Handlers - remove pills
    handleRemoveVendor(event) {
        const vid = event.currentTarget?.dataset?.id;
        if (!vid) return;
        // Remove vendor id
        this.selectedVendorIds = this.selectedVendorIds.filter(id => id !== vid);
        // Cascade remove all products for this vendor
        this.selectedProducts = this.selectedProducts.filter(p => p.Vendor_Principal__c !== vid);
        this.emitSelections();
    }

    handleRemoveProduct(event) {
        const pid = event.currentTarget?.dataset?.id;
        if (!pid) return;
        this.selectedProducts = this.selectedProducts.filter(p => p.Id !== pid);
        this.emitSelections();
    }

    // Clear buttons
    handleClearAllVendors() {
        this.selectedVendorIds = [];
        this.selectedProducts = [];
        this.vendorSearchTerm = '';
        this.productSearchTerm = '';
        this.emitSelections();
    }

    handleClearAllProducts() {
        this.selectedProducts = [];
        this.productSearchTerm = '';
        this.emitSelections();
    }


    // Utility toast
    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    normalizeError(e) {
        if (!e) return 'Unknown error';
        if (Array.isArray(e.body)) return e.body.map(x => x.message).join('; ');
        if (e.body && typeof e.body.message === 'string') return e.body.message;
        if (typeof e.message === 'string') return e.message;
        return JSON.stringify(e);
    }
}