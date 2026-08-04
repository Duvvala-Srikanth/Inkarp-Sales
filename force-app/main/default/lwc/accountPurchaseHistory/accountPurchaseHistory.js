import { LightningElement, api, wire, track } from 'lwc';
import getPurchaseHistory from '@salesforce/apex/AccountPurchaseHistoryController.getPurchaseHistory';
import { refreshApex } from '@salesforce/apex';

export default class AccountPurchaseHistory extends LightningElement {
    @api recordId;

    @track rows = [];
    errorMessage;
    isLoading = true;
    wiredResult;

    columns = [
        { label: 'Product Name', fieldName: 'productName', type: 'text' },
        { label: 'Brand', fieldName: 'brand', type: 'text' },
        { label: 'Purchase Date', fieldName: 'purchaseDateFormatted', type: 'text' },
        { label: 'Quantity', fieldName: 'quantity', type: 'number', cellAttributes: { alignment: 'right' } }
    ];

    get hasRows() {
        return Array.isArray(this.rows) && this.rows.length > 0;
    }

    get noteLimitReached() {
        return Array.isArray(this.rows) && this.rows.length === 100;
    }

    connectedCallback() {
        this.isLoading = true;
    }

    @wire(getPurchaseHistory, { accountId: '$recordId' })
    wiredPurchaseHistory(result) {
        this.wiredResult = result;
        const { data, error } = result || {};
        if (data) {
            this.rows = (data || []).map((item, index) => {
                return {
                    __key: String(index),
                    productName: item.productName,
                    brand: item.brand,
                    purchaseDateFormatted: this.formatDate(item.purchaseDate),
                    quantity: item.quantity
                };
            });
            this.errorMessage = undefined;
            this.isLoading = false;
        } else if (error) {
            // eslint-disable-next-line no-console
            console.error('getPurchaseHistory error', error);
            this.rows = [];
            this.errorMessage = 'Unable to load purchase history.';
            this.isLoading = false;
        }
    }

    async handleRetry() {
        this.isLoading = true;
        try {
            await refreshApex(this.wiredResult);
        } catch (e) {
            // noop
        } finally {
            this.isLoading = false;
        }
    }

    formatDate(dateStr) {
        if (!dateStr) {
            return '';
        }
        try {
            // Expecting YYYY-MM-DD from Apex Date serialization
            const parts = String(dateStr).split('-').map((n) => parseInt(n, 10));
            if (parts.length === 3) {
                const dt = new Date(Date.UTC(parts[0], parts[1] - 1, parts[2]));
                return new Intl.DateTimeFormat('en-GB', {
                    day: '2-digit',
                    month: 'short',
                    year: 'numeric'
                }).format(dt);
            }
            return String(dateStr);
        } catch (e) {
            return String(dateStr);
        }
    }
}