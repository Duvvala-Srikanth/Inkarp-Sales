import { LightningElement, api, track } from 'lwc';
import getActivePricebooks from '@salesforce/apex/QuoteProductController.getActivePricebooks';
import searchProducts from '@salesforce/apex/QuoteProductController.searchProducts';
import getProductsByPbeIds from '@salesforce/apex/QuoteProductController.getProductsByPbeIds';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class QuoteProductSelector extends LightningElement {
    @api opportunityId;

    @track pricebookOptions = [];
    @track selectedPricebookId;
    @track searchTerm = '';

    rows = [];
    @track displayRows = [];
    @track selectedRowKeys = [];

    @track isLoading = false;

    _preselectedItems = [];

    @api
    get preselectedItems() {
        return this._preselectedItems || [];
    }
    set preselectedItems(val) {
        this._preselectedItems = Array.isArray(val) ? val : [];
        if (!this._preselectedItems.length) return;
        if (this.rows.length) {
            this._syncSelectedKeys();
            this.refreshDisplayRows();
        }
        // If product loading already finished before preselectedItems arrived,
        // loadMissingPreselectedRows was called with an empty list — re-run it now.
        if (!this.hasMore && !this.isLoading) {
            this.loadMissingPreselectedRows();
        }
    }

    _syncSelectedKeys() {
        const preIds = (this._preselectedItems || [])
            .map(i => i.pricebookEntryId)
            .filter(id => id && !this._manuallyDeselected.has(id));
        const merged = new Set([...this.selectedRowKeys, ...preIds]);
        this.selectedRowKeys = Array.from(merged);
    }

    @api initialPricebookId;

    pageSize = 50;
    pageNumber = 1;
    hasMore = true;

    _manuallyDeselected = new Set();

    columns = [
        { label: 'Product Name', fieldName: 'productName', sortable: true },
        { label: 'Product Code', fieldName: 'productCode', sortable: true },
        { label: 'Part Number', fieldName: 'partNumber' },
        { label: 'Vendor Name', fieldName: 'vendorName' },
        { label: 'Product Category', fieldName: 'productCategory' },
        { label: 'Product Sub-Category', fieldName: 'productSubCategory' },
        { label: 'List Price', fieldName: 'unitPrice', type: 'currency', typeAttributes: { currencyCode: { fieldName: 'currencyIsoCode' } } }
    ];

    connectedCallback() {
        this.loadPricebooks();
    }

    refreshDisplayRows() {
        const setSel = new Set(this.selectedRowKeys || []);
        const copy = [...this.rows];
        copy.sort((a, b) => {
            const aSel = setSel.has(a.pricebookEntryId) ? 1 : 0;
            const bSel = setSel.has(b.pricebookEntryId) ? 1 : 0;
            return bSel - aSel;
        });
        this.displayRows = copy;
    }

    applyPreselection() {
        const ids = (this._preselectedItems || [])
            .map(i => i.pricebookEntryId)
            .filter(id => id && !this._manuallyDeselected.has(id));
        if (!ids.length) return;
        const merged = new Set([...this.selectedRowKeys, ...ids]);
        this.selectedRowKeys = Array.from(merged);
        this.refreshDisplayRows();
    }

    get hasPricebook() {
        return !!this.selectedPricebookId;
    }

    get selectedCount() {
        return this.selectedRowKeys.length || 0;
    }

    get isNextDisabled() {
        return this.selectedRowKeys.length === 0;
    }

    async loadPricebooks() {
        try {
            const books = await getActivePricebooks();
            this.pricebookOptions = (books || []).map(b => ({ label: b.Name, value: b.Id }));
            if (this.pricebookOptions.length) {
                this.selectedPricebookId = this.initialPricebookId || this.pricebookOptions[0].value;
                await this.resetAndLoad();
            }
        } catch (e) {
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error', message: 'Unable to load price books', variant: 'error'
            }));
        }
    }

    async resetAndLoad() {
        // Preserve rows for currently selected keys across searches
        const alreadySelectedRows = this.rows.filter(r =>
            (this.selectedRowKeys || []).includes(r.pricebookEntryId)
        );
        this.rows = [...alreadySelectedRows];
        this.displayRows = [];
        this.pageNumber = 1;
        this.hasMore = true;

        // Sync keys now — covers edit mode where preselectedItems set before load
        this._syncSelectedKeys();

        await this.loadProducts();
    }

    handlePricebookChange(event) {
        this.selectedPricebookId = event.detail.value;
        this.resetAndLoad();
    }

    handleSearchTermChange(event) {
        this.searchTerm = event.detail.value;
    }

    handleSearch() {
        this.resetAndLoad();
    }

    async loadProducts() {
        if (!this.selectedPricebookId || !this.hasMore) return;
        this.isLoading = true;
        try {
            const data = await searchProducts({
                pricebookId: this.selectedPricebookId,
                searchTerm: this.searchTerm,
                pageSize: this.pageSize,
                pageNumber: this.pageNumber,
                opportunityId: this.opportunityId
            });

            const newRows = (data || []).map(d => ({
                pricebookEntryId: d.pricebookEntryId,
                productName: d.productName,
                productCode: d.productCode,
                partNumber: d.partNumber,
                vendorName: d.vendorName,
                vendorPrincipalName: d.vendorPrincipalName,
                productCategory: d.productCategory,
                productSubCategory: d.productSubCategory,
                unitPrice: d.unitPrice,
                currencyIsoCode: d.currencyIsoCode,
                maximumDiscountAllowed: d.maximumDiscountAllowed ?? null
            }));

            const validRows = newRows.filter(r => r.pricebookEntryId);
            const existingIds = new Set(this.rows.map(r => r.pricebookEntryId));
            const appendRows = validRows.filter(r => !existingIds.has(r.pricebookEntryId));
            this.rows = [...this.rows, ...appendRows];

            if (newRows.length < this.pageSize) {
                this.hasMore = false;
                await this.loadMissingPreselectedRows();
            } else {
                this.pageNumber += 1;
            }

            this._syncSelectedKeys();
            this.refreshDisplayRows();

        } catch (e) {
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error', message: 'Unable to load products', variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    async loadMissingPreselectedRows() {
        const preItems = this._preselectedItems || [];
        if (!preItems.length) return;

        const loadedIds = new Set(this.rows.map(r => r.pricebookEntryId));
        const missingIds = preItems
            .map(i => i.pricebookEntryId)
            .filter(id => id && !loadedIds.has(id));

        if (!missingIds.length) return;

        try {
            const data = await getProductsByPbeIds({ pbeIds: missingIds });
            const missingRows = (data || []).map(d => ({
                pricebookEntryId: d.pricebookEntryId,
                productName: d.productName,
                productCode: d.productCode,
                partNumber: d.partNumber,
                vendorName: d.vendorName,
                vendorPrincipalName: d.vendorPrincipalName,
                productCategory: d.productCategory,
                productSubCategory: d.productSubCategory,
                unitPrice: d.unitPrice,
                currencyIsoCode: d.currencyIsoCode,
                maximumDiscountAllowed: d.maximumDiscountAllowed ?? null
            }));
            this.rows = [...missingRows, ...this.rows];
        } catch(e) {
            console.error('Failed to load missing preselected rows:', e);
        }
    }

    handleLoadMore(event) {
        if (this.isLoading || !this.hasMore) {
            if (event && event.target) event.target.isLoading = false;
            return;
        }
        if (event && event.target) event.target.isLoading = true;
        this.loadProducts().finally(() => {
            if (event && event.target) event.target.isLoading = false;
        });
    }

    handleRowSelection(event) {
        const selectedRows = event.detail.selectedRows || [];
        const selectedNow = new Set(selectedRows.map(r => r.pricebookEntryId));
        const visibleIds = new Set(this.displayRows.map(r => r.pricebookEntryId));

        const updated = new Set(this.selectedRowKeys);

        for (const id of visibleIds) {
            if (selectedNow.has(id)) {
                updated.add(id);
                this._manuallyDeselected.delete(id);
            } else {
                updated.delete(id);
                this._manuallyDeselected.add(id);
            }
        }

        this.selectedRowKeys = Array.from(updated);
        this.refreshDisplayRows();
    }

    handleNext() {
        const selectedSet = new Set(this.selectedRowKeys);

        const preMap = {};
        (this.preselectedItems || []).forEach(i => { preMap[i.pricebookEntryId] = i; });

        const loadedMap = {};
        this.rows.forEach(r => { loadedMap[r.pricebookEntryId] = r; });

        const items = Array.from(selectedSet)
            .filter(Boolean)
            .map(pbeId => {
                const loaded = loadedMap[pbeId];
                const pre    = preMap[pbeId];
                return {
                    pricebookEntryId: pbeId,
                    quantity:    pre?.quantity    || 1,
                    // ── FIX: prefer loaded (live from search/PBE fetch) then
                    // fall back to pre (saved on quote) so names always show
                    productName: loaded?.productName || pre?.productName || null,
                    productCode: loaded?.productCode || pre?.productCode || null,
                    vendorPrincipalName: loaded?.vendorPrincipalName || pre?.vendorPrincipalName || null,
                    unitPrice: (pre?.unitPrice != null) ? pre.unitPrice : (loaded?.unitPrice != null ? loaded.unitPrice : null),
                    discount: (pre?.discount !== null && pre?.discount !== undefined) ? pre.discount : null,
                    listPrice:   pre?.listPrice || null,
                    customListPrice: pre?.customListPrice || null,
                    maxDiscountAllowed: loaded?.maximumDiscountAllowed ?? pre?.maxDiscountAllowed ?? null,
                    approvalComments: pre?.approvalComments || null
                };
            });

        this.dispatchEvent(new CustomEvent('next', {
            detail: { pricebookId: this.selectedPricebookId, items },
            bubbles: true, composed: true
        }));
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel', {
            bubbles: true,
            composed: true
        }));
    }
}