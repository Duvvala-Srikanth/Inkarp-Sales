import { LightningElement, api, track } from 'lwc';
import searchProducts from '@salesforce/apex/QuoteProductController.searchProducts';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class OptionalProductPicker extends LightningElement {
    @api pricebookId;
    @api opportunityId;

    @track searchTerm = '';
    @track isLoading = false;

    // PERF: removed @track from arrays — LWC reassignment reactivity is
    // sufficient; @track was forcing expensive deep diffing on every row append.
    rows = [];
    displayRows = [];
    selectedRowKeys = [];

    @api
    get selectedIds() {
        return this._selectedIds || [];
    }
    set selectedIds(val) {
        this._selectedIds = Array.isArray(val) ? [...val] : [];
        this.selectedRowKeys = [...this._selectedIds];
        this.refreshDisplayRows();
    }

    get _preselectedSet() {
        return new Set(this._selectedIds || []);
    }

    pageSize = 50;
    pageNumber = 1;
    hasMore = true;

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
        if (this._selectedIds && this._selectedIds.length) {
            this.selectedRowKeys = [...this._selectedIds];
        }
        this.resetAndLoad();
    }

    get isAddDisabled() {
        const pre = this._preselectedSet;
        const newCount = (this.selectedRowKeys || []).filter(k => !pre.has(k)).length;
        return newCount === 0;
    }

    refreshDisplayRows() {
    const setSel = new Set(this.selectedRowKeys || []);
    const pre = this._preselectedSet;
    const copy = (Array.isArray(this.rows) ? [...this.rows] : [])
        .filter(r => !pre.has(r.pricebookEntryId)); // ← exclude already-added products
    copy.sort((a, b) => {
        const aSel = setSel.has(a.pricebookEntryId) ? 1 : 0;
        const bSel = setSel.has(b.pricebookEntryId) ? 1 : 0;
        return bSel - aSel;
    });
    this.displayRows = copy;
}

    handleSearchTermChange(e) {
        this.searchTerm = e.detail.value;
    }

    handleSearch() {
        this.resetAndLoad();
    }

    async resetAndLoad() {
        this.rows = [];
        this.displayRows = [];
        this.pageNumber = 1;
        this.hasMore = true;
        if (!Array.isArray(this.selectedRowKeys)) {
            this.selectedRowKeys = [];
        }
        await this.loadProducts();
        this.refreshDisplayRows();
    }

    async loadProducts() {
        if (!this.pricebookId || !this.hasMore) return;
        this.isLoading = true;
        try {
            const data = await searchProducts({
                pricebookId: this.pricebookId,
                searchTerm: this.searchTerm,
                pageSize: this.pageSize,
                pageNumber: this.pageNumber,
                // Show ALL products in the picker irrespective of Opportunity vendors
                opportunityId: null
            });

            const newRows = (data || []).map(d => ({
                pricebookEntryId: d.pricebookEntryId,
                productName: d.productName,
                productCode: d.productCode,
                partNumber: d.partNumber,
                vendorName: d.vendorName,
                productCategory: d.productCategory,
                productSubCategory: d.productSubCategory,
                unitPrice: d.unitPrice,
                currencyIsoCode: d.currencyIsoCode
            }));

            const validRows = newRows.filter(r => r.pricebookEntryId);
            const existingIds = new Set(this.rows.map(r => r.pricebookEntryId));
            const appendRows = validRows.filter(r => !existingIds.has(r.pricebookEntryId));
            this.rows = [...this.rows, ...appendRows];

            if (newRows.length < this.pageSize) {
                this.hasMore = false;
            } else {
                this.pageNumber += 1;
            }
        } catch (e) {
            console.error(e);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Unable to load products',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
            this.refreshDisplayRows();
            this.selectedRowKeys = [...(this.selectedRowKeys || [])];
        }
    }

    handleLoadMore(event) {
        if (this.isLoading || !this.hasMore) {
            if (event && event.target) {
                event.target.isLoading = false;
            }
            return;
        }
        if (event && event.target) {
            event.target.isLoading = true;
        }
        this.loadProducts().finally(() => {
            if (event && event.target) {
                event.target.isLoading = false;
            }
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
        } else {
            updated.delete(id);
        }
    }

    this.selectedRowKeys = Array.from(updated);
    this.refreshDisplayRows();
}

    handleAdd() {
        const pre = this._preselectedSet;
        const setSel = new Set((this.selectedRowKeys || []).filter(k => !pre.has(k)));
        const selected = (this.rows || []).filter(r => setSel.has(r.pricebookEntryId));
        this.dispatchEvent(new CustomEvent('add', {
            detail: { rows: selected },
            bubbles: true,
            composed: true
        }));
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel', { bubbles: false, composed: false }));
    }
}