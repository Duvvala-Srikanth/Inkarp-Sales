import { LightningElement, api } from 'lwc';

export default class LeadDynamicInput extends LightningElement {
    @api fieldApiName;
    @api label;
    @api fieldType = 'string';
    @api value;
    @api required = false;
    @api disabled = false;
    @api options = [];
    @api errorMessage = '';
    @api showErrorMessage = false;

    get formElementClass() {
        return 'slds-form-element';
    }

    get labelClass() {
        return 'slds-form-element__label';
    }

    get isDisplayMode() {
        return this.disabled;
    }

    get normalizedType() {
        return (this.fieldType || 'string').toLowerCase();
    }

    get isPicklist() {
        return this.normalizedType === 'picklist';
    }

    get isMultiPicklist() {
        return this.normalizedType === 'multipicklist';
    }

    get isTextArea() {
        return this.normalizedType === 'textarea' || this.normalizedType === 'longtextarea';
    }

    get isCheckbox() {
        return this.normalizedType === 'boolean';
    }

    get isDate() {
        return this.normalizedType === 'date';
    }

    get isDateTime() {
        return this.normalizedType === 'datetime';
    }

    get isNumber() {
        return ['double', 'currency', 'percent', 'int', 'integer', 'long'].includes(this.normalizedType);
    }

    get isEmail() {
        return this.normalizedType === 'email';
    }

    get isPhone() {
        return this.normalizedType === 'phone';
    }

    get isUrl() {
        return this.normalizedType === 'url';
    }

    get inputType() {
        if (this.isDate) {
            return 'date';
        }
        if (this.isDateTime) {
            return 'datetime-local';
        }
        if (this.isNumber) {
            return 'number';
        }
        if (this.isEmail) {
            return 'email';
        }
        if (this.isPhone) {
            return 'tel';
        }
        if (this.isUrl) {
            return 'url';
        }
        return 'text';
    }

    get showDefaultInput() {
        return !this.isPicklist && !this.isTextArea && !this.isCheckbox && !this.isMultiPicklist;
    }

    get showError() {
        return this.showErrorMessage && Boolean(this.errorMessage);
    }

    get normalizedValue() {
        return this.value ?? '';
    }

    get normalizedCheckboxValue() {
        return this.value === true || this.value === 'true' || this.value === 1 || this.value === '1';
    }

    get normalizedInputValue() {
        return this.normalizedValue;
    }

    get normalizedTextAreaValue() {
        return this.normalizedValue;
    }

    get normalizedPicklistValue() {
        return this.normalizedValue;
    }

    get normalizedMultiPicklistValues() {
        if (Array.isArray(this.value)) {
            return this.value;
        }
        if (typeof this.value === 'string' && this.value.trim() !== '') {
            return this.value.split(';');
        }
        return [];
    }

    get displayValue() {
        if (this.isCheckbox) {
            return this.normalizedCheckboxValue ? 'True' : '';
        }
        if (this.isMultiPicklist) {
            return this.normalizedMultiPicklistValues.join('; ');
        }
        if (this.value === null || this.value === undefined) {
            return '';
        }
        return String(this.value);
    }

    get hasDisplayValue() {
        return this.displayValue.trim() !== '';
    }

    get isDisplayEmail() {
        return this.isDisplayMode && this.isEmail;
    }

    get isDisplayPhone() {
        return this.isDisplayMode && this.isPhone;
    }

    get isDisplayUrl() {
        return this.isDisplayMode && this.isUrl;
    }

    get isDisplayText() {
        return this.isDisplayMode && !this.isDisplayEmail && !this.isDisplayPhone && !this.isDisplayUrl;
    }

    get emailHref() {
        return this.hasDisplayValue ? `mailto:${this.displayValue}` : null;
    }

    get phoneHref() {
        return this.hasDisplayValue ? `tel:${this.displayValue}` : null;
    }

    get computedOptions() {
        const selectedValues = new Set(this.normalizedMultiPicklistValues);
        return (this.options || []).map((option) => ({
            label: option.label,
            value: option.value,
            selected: selectedValues.has(option.value)
        }));
    }

    get isReadOnly() {
        return this.disabled;
    }

    get isTextLikeInput() {
        return !this.isCheckbox;
    }

    get maxLength() {
        return this.normalizedType === 'phone' ? 20 : null;
    }

    handleChange(event) {
        let nextValue;

        if (this.isCheckbox) {
            nextValue = Boolean(event.target.checked);
        } else if (this.isMultiPicklist) {
            nextValue = Array.from(event.target.selectedOptions || [])
                .map((option) => option.value)
                .join(';');
        } else {
            nextValue = event.target.value;
        }

        if (nextValue === '') {
            nextValue = null;
        }

        this.dispatchEvent(
            new CustomEvent('fieldchange', {
                detail: {
                    fieldApiName: this.fieldApiName,
                    value: nextValue
                },
                bubbles: true,
                composed: true
            })
        );
    }

    handleCheckboxChange(event) {
        this.dispatchEvent(
            new CustomEvent('fieldchange', {
                detail: {
                    fieldApiName: this.fieldApiName,
                    value: Boolean(event.target.checked)
                },
                bubbles: true,
                composed: true
            })
        );
    }

    @api
    focusInput() {
        const input = this.template.querySelector('.lead-dynamic-input-control');
        if (input && typeof input.focus === 'function') {
            input.focus();
        }
    }
}