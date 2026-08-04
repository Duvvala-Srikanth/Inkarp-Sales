import { LightningElement, track } from 'lwc';
import { NavigationMixin }        from 'lightning/navigation';
import { ShowToastEvent }         from 'lightning/platformShowToastEvent';
import createSalesOrder           from '@salesforce/apex/CreateSalesOrderCtrl.createSalesOrder';
import searchQuotes               from '@salesforce/apex/CreateSalesOrderCtrl.searchQuotes';

const fmtDate = (d) => {
    try {
        return new Date(d).toLocaleDateString('en-IN', {
            day: '2-digit', month: 'short', year: 'numeric'
        });
    } catch (e) { return d; }
};

export default class CreateSalesOrder extends NavigationMixin(LightningElement) {

    @track accountId;
    @track quoteId;
    @track saleOrder;
    @track multiBrandSO        = false;
    @track expectedDeliveryDate;
    @track saving              = false;
    @track errorMessage        = '';

    // Quote search
    @track quoteSearch         = '';
    @track quoteResults        = [];
    @track showQuoteDropdown   = false;
    @track selectedQuote       = null;
    _searchTimer               = null;

    // Today's date — set as EffectiveDate by Apex, shown read-only here
    get todayFormatted() {
        return fmtDate(new Date().toISOString().slice(0, 10));
    }

    get saveLabel() {
        return this.saving ? 'Saving…' : 'Save';
    }


    // ── Handlers ──────────────────────────────────────────────────────────────

    handleAccountChange(event) {
        this.accountId    = event.detail?.recordId ?? null;
        this.errorMessage = '';
    }

    handleQuoteSearch(event) {
        const term = event.detail.value;
        this.quoteSearch = term;
        clearTimeout(this._searchTimer);
        if (!term || term.length < 1) {
            this.quoteResults      = [];
            this.showQuoteDropdown = false;
            return;
        }
        this._searchTimer = setTimeout(() => {
            searchQuotes({ searchTerm: term })
                .then(data => {
                    this.quoteResults      = data || [];
                    this.showQuoteDropdown = true;
                })
                .catch(() => {
                    this.quoteResults      = [];
                    this.showQuoteDropdown = false;
                });
        }, 300);
    }

    handleQuoteSelect(event) {
        const id     = event.currentTarget.dataset.id;
        const number = event.currentTarget.dataset.number;
        const name   = event.currentTarget.dataset.name;
        this.quoteId           = id;
        this.selectedQuote     = { id, quoteNumber: number, name };
        this.showQuoteDropdown = false;
        this.quoteSearch       = '';
        this.errorMessage      = '';
    }

    handleQuoteClear() {
        this.quoteId       = null;
        this.selectedQuote = null;
        this.quoteSearch   = '';
    }

    handleSaleOrderChange(event) {
        this.saleOrder = event.detail?.value ?? null;
    }

    handleMultiBrandChange(event) {
        this.multiBrandSO = event.target.checked;
    }

    handleDeliveryDateChange(event) {
        this.expectedDeliveryDate = event.detail?.value ?? null;
    }

    handleCancel() {
        // Navigate back to the Order list
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Order', actionName: 'list' },
            state: { filterName: 'Recent' }
        });
    }

    async handleSave() {
        this.errorMessage = '';

        if (!this.accountId) {
            this.errorMessage = 'Account Name is required.';
            return;
        }

        this.saving = true;
        try {
            const result = await createSalesOrder({
                accountId:            this.accountId,
                quoteId:              this.quoteId              || null,
                saleOrder:            this.saleOrder            || null,
                multiBrandSO:         this.multiBrandSO,
                expectedDeliveryDate: this.expectedDeliveryDate || null
            });

            if (result.error) {
                this.errorMessage = result.error;
                return;
            }

            this.dispatchEvent(new ShowToastEvent({
                title:   'Sales Order Created',
                message: 'Redirecting to the new Sales Order…',
                variant: 'success'
            }));

            // Navigate to the newly created Order record
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: {
                    recordId:   result.orderId,
                    objectApiName: 'Order',
                    actionName: 'view'
                }
            });

        } catch (e) {
            this.errorMessage = e?.body?.message || 'An unexpected error occurred.';
        } finally {
            this.saving = false;
        }
    }
}